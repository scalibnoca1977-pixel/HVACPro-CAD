package main

import (
	"fmt"
	"math"
)

// Engineering calculators for HVACPro Studio (hydraulics, thermal, cleanroom, seismic, smoke).

type DuctCalcResult struct {
	Shape     string  `json:"shape"`
	W         float64 `json:"w_mm"`
	H         float64 `json:"h_mm"`
	Area      float64 `json:"area_m2"`
	De        float64 `json:"de_mm"`
	V         float64 `json:"v_ms"`
	Re        float64 `json:"re"`
	Lambda    float64 `json:"lambda"`
	Pd        float64 `json:"pd_pa"`
	Rm        float64 `json:"rm_pam"`
	DpTotal   float64 `json:"dp_total_pa"`
	Thickness float64 `json:"thickness_mm"`
}

func CalcDuct(qM3h float64, shape string, wMm, hMm, lenM, zeta float64) DuctCalcResult {
	var area, de float64
	if shape == "ROUND" {
		de = wMm / 1000.0
		area = 0.25 * math.Pi * de * de
		hMm = wMm
	} else {
		wm, hm := wMm/1000.0, hMm/1000.0
		area = wm * hm
		de = 2.0 * wm * hm / (wm + hm)
	}
	v := (qM3h / 3600.0) / math.Max(1e-6, area)
	re := v * de / 15.06e-6
	lam := 0.02
	if re > 2300 {
		lam = 0.11 * math.Pow(0.00015/de+68.0/re, 0.25)
	} else if re > 1 {
		lam = 64.0 / re
	}
	pd := 0.5 * 1.2 * v * v
	rm := (lam / math.Max(1e-6, de)) * pd
	dpTot := rm*lenM + zeta*pd
	b := math.Max(wMm, hMm)
	thk := 1.2
	switch {
	case b <= 320:
		thk = 0.5
	case b <= 630:
		thk = 0.6
	case b <= 1000:
		thk = 0.75
	case b <= 2000:
		thk = 1.0
	}
	return DuctCalcResult{
		Shape: shape, W: wMm, H: hMm,
		Area: roundN(area, 4), De: roundN(de*1000, 1), V: roundN(v, 2),
		Re: roundN(re, 0), Lambda: roundN(lam, 4), Pd: roundN(pd, 2),
		Rm: roundN(rm, 2), DpTotal: roundN(dpTot, 1), Thickness: thk,
	}
}

type PipeBranchIn struct {
	Name   string  `json:"name"`
	Flow   float64 `json:"flow_m3h"`
	DN     int     `json:"dn"`
	Len    float64 `json:"len_m"`
	Zeta   float64 `json:"zeta"`
	EquipK float64 `json:"equip_kpa"`
}

type PipeBranchOut struct {
	Name    string  `json:"name"`
	Flow    float64 `json:"flow_m3h"`
	DN      int     `json:"dn"`
	V       float64 `json:"v_ms"`
	Rm      float64 `json:"rm_pam"`
	DpTotal float64 `json:"dp_kpa"`
	Excess  float64 `json:"excess_kpa"`
	KvReq   float64 `json:"kv_req"`
	Status  string  `json:"status"`
}

var pipeInnerDia = map[int]float64{
	15: 15.75, 20: 21.25, 25: 27.0, 32: 35.75, 40: 41.0, 50: 53.0,
	65: 68.0, 80: 80.5, 100: 106.0, 125: 131.0, 150: 157.0,
	200: 207.0, 250: 259.0, 300: 311.0, 350: 361.0, 400: 410.0,
}

func CalcPipeNetwork(branches []PipeBranchIn, isHot bool) (map[string]interface{}) {
	rho, nu := 999.0, 1.307e-6
	if isHot {
		rho, nu = 988.0, 0.556e-6
	}
	outs := make([]PipeBranchOut, 0, len(branches))
	dpMax := 0.0
	dpMin := 1e9
	for _, b := range branches {
		diMm, ok := pipeInnerDia[b.DN]
		if !ok {
			diMm = float64(b.DN)
		}
		di := diMm / 1000.0
		area := 0.25 * math.Pi * di * di
		v := (b.Flow / 3600.0) / math.Max(1e-6, area)
		re := v * di / nu
		lam := 0.025
		if re > 2300 {
			lam = 0.11 * math.Pow(0.0002/di+68.0/re, 0.25)
		}
		pd := 0.5 * rho * v * v
		rm := (lam / di) * pd
		dpKpa := (rm*b.Len+b.Zeta*pd)/1000.0 + b.EquipK
		if dpKpa > dpMax {
			dpMax = dpKpa
		}
		if dpKpa < dpMin {
			dpMin = dpKpa
		}
		outs = append(outs, PipeBranchOut{
			Name: b.Name, Flow: b.Flow, DN: b.DN,
			V: roundN(v, 2), Rm: roundN(rm, 1), DpTotal: roundN(dpKpa, 2),
		})
	}
	unbal := 0.0
	if dpMax > 0.01 && dpMin < 1e8 {
		unbal = 100.0 * (dpMax - dpMin) / dpMax
	}
	for i := range outs {
		ex := math.Max(0, dpMax-outs[i].DpTotal)
		outs[i].Excess = roundN(ex, 2)
		outs[i].KvReq = roundN(outs[i].Flow/math.Sqrt(math.Max(3.0, ex)/100.0), 2)
		if ex < 0.05 {
			outs[i].Status = "最不利环路"
		} else if 100.0*ex/math.Max(0.1, dpMax) <= 15.0 {
			outs[i].Status = "合格(<=15%)"
		} else {
			outs[i].Status = "需设平衡阀"
		}
	}
	return map[string]interface{}{
		"branches":     outs,
		"dp_max_kpa":   roundN(dpMax, 2),
		"unbalance":    roundN(unbal, 1),
		"gb50736_pass": unbal <= 15.0,
	}
}

type ThermalLayer struct {
	Name   string  `json:"name"`
	Thick  float64 `json:"thick_mm"`
	Lambda float64 `json:"lambda"`
}

func CalcWallThermal(layers []ThermalLayer, ti, to, rhi float64) map[string]interface{} {
	r0 := 0.11 + 0.04
	for _, l := range layers {
		if l.Thick > 0 && l.Lambda > 0.001 {
			r0 += (l.Thick / 1000.0) / l.Lambda
		}
	}
	kVal := 1.0 / r0
	tsi := ti - (ti-to)*0.11/r0
	st := SolvePsychro("tdb_rh", ti, rhi, 101.325, "IN")
	ok := tsi > st.Tdp
	return map[string]interface{}{
		"r0":      roundN(r0, 3),
		"k_val":   roundN(kVal, 3),
		"tsi":     roundN(tsi, 2),
		"td_in":   roundN(st.Tdp, 2),
		"pass":    ok,
		"verdict": fmt.Sprintf("K=%.3f W/(m2·K), 内表面 %.2f℃ vs 露点 %.2f℃ (%s)", kVal, tsi, st.Tdp, map[bool]string{true: "不结露-合格", false: "结露警告!"}[ok]),
	}
}
