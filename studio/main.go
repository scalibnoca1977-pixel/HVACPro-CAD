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

func newStudioMux() *http.ServeMux {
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

	// 6. Live Panel <-> Studio UI Sync & One-Click CAD DXF Insert
	uiStateFile := func() string {
		base := os.Getenv("APPDATA")
		if base == "" {
			if home, err := os.UserHomeDir(); err == nil {
				base = home
			}
		}
		if base == "" {
			return ""
		}
		return base + string(os.PathSeparator) + "GeekLabHVAC" + string(os.PathSeparator) + "ui_state.json"
	}
	readUIState := func() map[string]interface{} {
		st := map[string]interface{}{
			"theme":             "dark",
			"panel_bridge_port": 0,
			"cad_connected":     false,
			"cad_title":         "",
			"deepseek_ready":    false,
			"deepseek_model":    "deepseek-chat",
		}
		if p := uiStateFile(); p != "" {
			if raw, err := os.ReadFile(p); err == nil {
				_ = json.Unmarshal(raw, &st)
			}
		}
		return st
	}

	mux.HandleFunc("/api/ui-sync", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodPost {
			var req struct {
				Theme string `json:"theme"`
			}
			if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
				http.Error(w, err.Error(), http.StatusBadRequest)
				return
			}
			th := strings.ToLower(strings.TrimSpace(req.Theme))
			if th != "dark" && th != "light" {
				http.Error(w, "invalid theme", http.StatusBadRequest)
				return
			}
			st := readUIState()
			st["theme"] = th
			st["updated_at"] = time.Now().Unix()
			if p := uiStateFile(); p != "" {
				_ = os.MkdirAll(p[:strings.LastIndex(p, string(os.PathSeparator))], 0o755)
				if raw, err := json.MarshalIndent(st, "", "  "); err == nil {
					_ = os.WriteFile(p, raw, 0o644)
				}
			}
			// Forward live theme update to running HVACDockPanel bridge if present
			if portF, ok := st["panel_bridge_port"].(float64); ok && int(portF) > 0 {
				go func(port int, theme string) {
					c := &http.Client{Timeout: 800 * time.Millisecond}
					body := strings.NewReader(fmt.Sprintf(`{"theme":%q}`, theme))
					resp, err := c.Post(fmt.Sprintf("http://127.0.0.1:%d/api/theme", port), "application/json", body)
					if err == nil {
						resp.Body.Close()
					}
				}(int(portF), th)
			}
			writeJSON(w, st)
			return
		}
		writeJSON(w, readUIState())
	})

	mux.HandleFunc("/api/insert-to-cad", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "POST only", http.StatusMethodNotAllowed)
			return
		}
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
		// Always save a ready copy to %TEMP%/geeklab_studio_insert.dxf
		tmpDXF := os.TempDir() + string(os.PathSeparator) + "geeklab_studio_insert.dxf"
		_ = os.WriteFile(tmpDXF, dxfBytes, 0o644)

		st := readUIState()
		if portF, ok := st["panel_bridge_port"].(float64); ok && int(portF) > 0 {
			c := &http.Client{Timeout: 14 * time.Second}
			resp, err := c.Post(
				fmt.Sprintf("http://127.0.0.1:%d/api/cad-insert-dxf", int(portF)),
				"application/dxf",
				strings.NewReader(string(dxfBytes)),
			)
			if err == nil {
				defer resp.Body.Close()
				var brResp map[string]interface{}
				_ = json.NewDecoder(resp.Body).Decode(&brResp)
				if okVal, _ := brResp["ok"].(bool); okVal {
					writeJSON(w, map[string]interface{}{
						"ok":      true,
						"mode":    "live_cad",
						"message": brResp["message"],
						"path":    tmpDXF,
					})
					return
				}
			}
		}
		writeJSON(w, map[string]interface{}{
			"ok":      true,
			"mode":    "saved_temp",
			"message": "已生成零错误 R12 矢量 DXF 并保存至临时目录（未检测到在线侧边拖窗桥，可在 CAD 输入 HVAIRUN 或直接 INSERT 插入）",
			"path":    tmpDXF,
		})
	})

	// 7. Clean shutdown button for desktop users
	mux.HandleFunc("/api/shutdown", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]string{"status": "closing"})
		go func() {
			time.Sleep(350 * time.Millisecond)
			os.Exit(0)
		}()
	})

	return mux
}

func main() {
	portFlag := flag.Int("port", 0, "HTTP port (0 = auto select free localhost port)")
	noBrowser := flag.Bool("no-browser", false, "Do not auto-launch browser")
	flag.Parse()

	mux := newStudioMux()
	addr := fmt.Sprintf("127.0.0.1:%d", *portFlag)
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("Unable to bind localhost port: %v", err)
	}
	url := fmt.Sprintf("http://%s/", ln.Addr().String())
	fmt.Println("================================================================")
	fmt.Println("  GeekLab 暖通社 v6.1 (Apple HIG) - 联动式暖通焓湿图与工程计算工作站")
	fmt.Printf("  本地服务地址: %s\n", url)
	fmt.Println("  提示: 已启用与侧边拖窗实时主题同步及一键直插 CAD 图纸桥接。")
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
