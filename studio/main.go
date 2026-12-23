package main

import (
	"embed"
	"encoding/json"
	"flag"
	"fmt"
	"io/fs"
	"log"
	"net"
	"net/http"
	"os"
	"os/exec"
	"runtime"
	"strings"
	"time"
)

//go:embed static/*
var staticFiles embed.FS

func writeJSON(w http.ResponseWriter, v interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	_ = json.NewEncoder(w).Encode(v)
}

func openBrowser(url string) {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", url)
	case "darwin":
		cmd = exec.Command("open", url)
	default:
		cmd = exec.Command("xdg-open", url)
	}
	_ = cmd.Start()
}

func main() {
	portFlag := flag.Int("port", 0, "HTTP port (0 = auto select free localhost port)")
	noBrowser := flag.Bool("no-browser", false, "Do not auto-launch browser")
	flag.Parse()

	mux := http.NewServeMux()

	// Serve embedded frontend assets
	subFS, err := fs.Sub(staticFiles, "static")
	if err != nil {
		log.Fatal(err)
	}
	fileServer := http.FileServer(http.FS(subFS))
	mux.Handle("/", fileServer)

	// 1. Single moist-air state solver (6 input modes -> 15 properties)
	mux.HandleFunc("/api/state", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Mode  string  `json:"mode"`
			V1    float64 `json:"v1"`
			V2    float64 `json:"v2"`
			Alt   float64 `json:"alt"`
			Label string  `json:"label"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if req.Label == "" {
			req.Label = "P"
		}
		patm := AltToPatm(req.Alt)
		st := SolvePsychro(req.Mode, req.V1, req.V2, patm, req.Label)
		writeJSON(w, st)
	})

	// 2. All 12 HVAC Air-Handling Processes solver
	mux.HandleFunc("/api/process", func(w http.ResponseWriter, r *http.Request) {
		var req map[string]interface{}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		res := ComputeProcess(req)
		writeJSON(w, res)
	})

	// 3. Export current psychrometric chart + process directly to AutoCAD DXF
	mux.HandleFunc("/api/export/dxf", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			CoordMode   string                 `json:"coord_mode"`
			Alt         float64                `json:"alt"`
			ShowComfort bool                   `json:"show_comfort"`
			ShowDC      bool                   `json:"show_dc"`
			ProcessReq  map[string]interface{} `json:"process_req"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		var proc *ProcessResult
		if req.ProcessReq != nil {
			req.ProcessReq["alt"] = req.Alt
			p := ComputeProcess(req.ProcessReq)
			proc = &p
		}
		dxfBytes := ExportPsychroDXF(req.CoordMode, req.Alt, req.ShowComfort, req.ShowDC, proc)
		fname := fmt.Sprintf("HVACPro_Psychro_%s_%.0fm.dxf", req.CoordMode, req.Alt)
		w.Header().Set("Content-Type", "application/dxf")
		w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=%q", fname))
		_, _ = w.Write(dxfBytes)
	})

	// 4. Refrigerants list & P-h vapor-compression cycle
	mux.HandleFunc("/api/refrigerants", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, Refrigerants)
	})
	mux.HandleFunc("/api/cycle", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Code      string  `json:"code"`
			Tevap     float64 `json:"t_evap"`
			Tcond     float64 `json:"t_cond"`
			Superheat float64 `json:"superheat"`
			Subcool   float64 `json:"subcool"`
			EtaIsen   float64 `json:"eta_isen"`
			CapKw     float64 `json:"cap_kw"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		res := ComputeVaporCycle(req.Code, req.Tevap, req.Tcond, req.Superheat, req.Subcool, req.EtaIsen, req.CapKw)
		writeJSON(w, res)
	})

	// 5. Duct hydraulics, Pipe network balancing & Thermal K-value
	mux.HandleFunc("/api/duct", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Q     float64 `json:"q"`
			Shape string  `json:"shape"`
			W     float64 `json:"w"`
			H     float64 `json:"h"`
			Len   float64 `json:"len"`
			Zeta  float64 `json:"zeta"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, CalcDuct(req.Q, strings.ToUpper(req.Shape), req.W, req.H, req.Len, req.Zeta))
	})
	mux.HandleFunc("/api/pipe-balance", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			IsHot    bool           `json:"is_hot"`
			Branches []PipeBranchIn `json:"branches"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, CalcPipeNetwork(req.Branches, req.IsHot))
	})
	mux.HandleFunc("/api/thermal", func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Layers []ThermalLayer `json:"layers"`
			Ti     float64        `json:"ti"`
			To     float64        `json:"to"`
			Rhi    float64        `json:"rhi"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		writeJSON(w, CalcWallThermal(req.Layers, req.Ti, req.To, req.Rhi))
	})

	// 6. Clean shutdown button for desktop users
	mux.HandleFunc("/api/shutdown", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]string{"status": "closing"})
		go func() {
			time.Sleep(350 * time.Millisecond)
			os.Exit(0)
		}()
	})

	addr := fmt.Sprintf("127.0.0.1:%d", *portFlag)
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("Unable to bind localhost port: %v", err)
	}
	url := fmt.Sprintf("http://%s/", ln.Addr().String())
	fmt.Println("================================================================")
	fmt.Println("  HVACPro Studio v2.0 - 暖通焓湿图与专业工程计算桌面工作站")
	fmt.Printf("  本地服务地址: %s\n", url)
	fmt.Println("  提示: 保持此窗口运行，关闭此窗口或点击页面右上角[退出工作站]即可结束。")
	fmt.Println("================================================================")
	if !*noBrowser {
		go func() {
			time.Sleep(250 * time.Millisecond)
			openBrowser(url)
		}()
	}
	if err := http.Serve(ln, mux); err != nil {
		log.Fatal(err)
	}
}
