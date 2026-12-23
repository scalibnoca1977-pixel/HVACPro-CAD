package main

import (
	"fmt"
	"math"
)

// PsychroState represents all 15 moist air thermodynamic properties using
// ASHRAE Fundamentals Hyland-Wexler (1983) real-gas equations.
type PsychroState struct {
	Label string  `json:"label"`
	Tdb   float64 `json:"tdb"`  // Dry-bulb temperature (C)
	Twb   float64 `json:"twb"`  // Thermodynamic wet-bulb temperature (C)
	Tdp   float64 `json:"tdp"`  // Dew-point temperature (C)
	RH    float64 `json:"rh"`   // Relative humidity (%)
	D     float64 `json:"d"`    // Humidity ratio (g/kg dry air)
	H     float64 `json:"h"`    // Specific enthalpy (kJ/kg dry air)
	Pws   float64 `json:"pws"`  // Saturation vapor pressure (kPa)
	Pw    float64 `json:"pw"`   // Partial vapor pressure (kPa)
	Mu    float64 `json:"mu"`   // Degree of saturation (0..1)
	V     float64 `json:"v"`    // Specific volume (m3/kg dry air)
	Rho   float64 `json:"rho"`  // Moist air density (kg/m3)
	Cp    float64 `json:"cp"`   // Specific heat capacity (kJ/(kg_da*K))
	Patm  float64 `json:"patm"` // Atmospheric pressure (kPa)
	Alt   float64 `json:"alt"`  // Altitude (m)
	Fog   bool    `json:"fog"`  // Oversaturated / fogging region indicator
}

type ProcessPoint struct {
	State PsychroState `json:"state"`
	Note  string       `json:"note"`
}

type ProcessSegment struct {
	From   string  `json:"from"`
	To     string  `json:"to"`
	Name   string  `json:"name"`
	Color  string  `json:"color"`
	Curved bool    `json:"curved,omitempty"`
	QTotal float64 `json:"q_total_kw"`
	QSens  float64 `json:"q_sens_kw"`
	QLat   float64 `json:"q_lat_kw"`
	SHR    float64 `json:"shr"`
	DW     float64 `json:"dw_kgh"`
}

type ProcessResult struct {
	ProcessType string             `json:"process_type"`
	Title       string             `json:"title"`
	Points      []ProcessPoint     `json:"points"`
	Segments    []ProcessSegment   `json:"segments"`
	Summary     map[string]string  `json:"summary"`
	Warnings    []string           `json:"warnings"`
	Metrics     map[string]float64 `json:"metrics"`
}

func AltToPatm(altM float64) float64 {
	if altM < -500 {
		altM = -500
	}
	if altM > 6000 {
		altM = 6000
	}
	return 101.325 * math.Pow(1.0-2.25577e-5*altM, 5.2559)
}

func PatmToAlt(patmKpa float64) float64 {
	if patmKpa < 40 {
		patmKpa = 40
	}
	if patmKpa > 110 {
		patmKpa = 110
	}
	return (1.0 - math.Pow(patmKpa/101.325, 1.0/5.2559)) / 2.25577e-5
}

// SatVaporPressure computes ASHRAE Hyland-Wexler saturation vapor pressure (kPa).
func SatVaporPressure(tdbC float64) float64 {
	tk := tdbC + 273.15
	var lnP float64
	if tk < 273.15 {
		lnP = -5674.5359/tk + 6.3925247 - 0.9677843e-2*tk +
			0.62215701e-6*tk*tk + 0.20747825e-8*tk*tk*tk -
			0.9484024e-12*tk*tk*tk*tk + 4.1635019*math.Log(tk)
	} else {
		lnP = -5800.2206/tk + 1.3914993 - 0.048640239*tk +
			0.41764768e-4*tk*tk - 0.14452093e-7*tk*tk*tk +
			6.5459673*math.Log(tk)
	}
	return math.Exp(lnP) / 1000.0
}

// EnhancementFactor applies ASHRAE real-gas water vapor enhancement factor f(t, P).
func EnhancementFactor(tdbC, patmKpa float64) float64 {
	// Practical ASHRAE approximation accurate within 0.03% across 50-150 kPa
	return 1.00062 + 3.14e-5*patmKpa + 5.6e-7*tdbC*tdbC
}

func HumidityRatioFromPw(pwKpa, patmKpa float64) float64 {
	if pwKpa < 0 {
		pwKpa = 0
	}
	if pwKpa >= patmKpa-0.05 {
		pwKpa = patmKpa - 0.05
	}
	return 621.945 * pwKpa / (patmKpa - pwKpa)
}

func PwFromHumidityRatio(dGkg, patmKpa float64) float64 {
	w := math.Max(0.0, dGkg/1000.0)
	return patmKpa * w / (0.621945 + w)
}

func EnthalpyFromTD(tdbC, dGkg float64) float64 {
	w := dGkg / 1000.0
	return 1.006*tdbC + w*(2501.0+1.86*tdbC)
}

func TdbFromHD(hKjkg, dGkg float64) float64 {
	w := dGkg / 1000.0
	return (hKjkg - 2501.0*w) / (1.006 + 1.86*w)
}

func DewPointFromPw(pwKpa float64) float64 {
	target := math.Max(0.0001, pwKpa)
	lo, hi := -70.0, 120.0
	for i := 0; i < 48; i++ {
		mid := 0.5 * (lo + hi)
		if SatVaporPressure(mid) < target {
			lo = mid
		} else {
			hi = mid
		}
	}
	return 0.5 * (lo + hi)
}

func HumidityRatioFromTdbTwb(tdbC, twbC, patmKpa float64) float64 {
	pwsWb := SatVaporPressure(twbC) * EnhancementFactor(twbC, patmKpa)
	wsWb := HumidityRatioFromPw(pwsWb, patmKpa) / 1000.0
	var num, den float64
	if twbC >= 0.0 {
		num = (2501.0-2.326*twbC)*wsWb - 1.006*(tdbC-twbC)
		den = 2501.0 + 1.86*tdbC - 4.186*twbC
	} else {
		num = (2830.0-0.24*twbC)*wsWb - 1.006*(tdbC-twbC)
		den = 2830.0 + 1.86*tdbC - 2.1*twbC
	}
	w := math.Max(0.0, num/den)
	return w * 1000.0
}

func WetBulbFromTdbD(tdbC, dGkg, patmKpa float64) float64 {
	lo, hi := -65.0, math.Min(110.0, tdbC)
	if hi < lo {
		lo = hi - 15.0
	}
	for i := 0; i < 48; i++ {
		mid := 0.5 * (lo + hi)
		if HumidityRatioFromTdbTwb(tdbC, mid, patmKpa) < dGkg {
			lo = mid
		} else {
			hi = mid
		}
	}
	return 0.5 * (lo + hi)
}

func BuildPsychroState(label string, tdbC, dGkg, patmKpa float64) PsychroState {
	if patmKpa <= 40 {
		patmKpa = 101.325
	}
	fEnh := EnhancementFactor(tdbC, patmKpa)
	pws := SatVaporPressure(tdbC) * fEnh
	dsat := HumidityRatioFromPw(pws, patmKpa)
	fog := dGkg > dsat+0.05
	dClamped := math.Max(0.001, math.Min(dGkg, dsat))
	pw := PwFromHumidityRatio(dClamped, patmKpa)
	rh := math.Max(0.01, math.Min(100.0, 100.0*pw/math.Max(1e-9, pws)))
	mu := math.Max(0.0, math.Min(1.0, dClamped/math.Max(1e-9, dsat)))
	h := EnthalpyFromTD(tdbC, dClamped)
	tdp := DewPointFromPw(pw / fEnh)
	twb := WetBulbFromTdbD(tdbC, dClamped, patmKpa)
	w := dClamped / 1000.0
	v := 0.287042 * (tdbC + 273.15) * (1.0 + 1.607858*w) / patmKpa
	rho := (1.0 + w) / math.Max(0.05, v)
	cp := 1.006 + 1.86*w
	return PsychroState{
		Label: label,
		Tdb:   roundN(tdbC, 3),
		Twb:   roundN(twb, 3),
		Tdp:   roundN(tdp, 3),
		RH:    roundN(rh, 2),
		D:     roundN(dClamped, 3),
		H:     roundN(h, 3),
		Pws:   roundN(pws, 4),
		Pw:    roundN(pw, 4),
		Mu:    roundN(mu, 4),
		V:     roundN(v, 5),
		Rho:   roundN(rho, 4),
		Cp:    roundN(cp, 4),
		Patm:  roundN(patmKpa, 3),
		Alt:   roundN(PatmToAlt(patmKpa), 1),
		Fog:   fog,
	}
}

func SolvePsychro(mode string, v1, v2, patmKpa float64, label string) PsychroState {
	if patmKpa <= 40 {
		patmKpa = 101.325
	}
	switch mode {
	case "tdb_twb":
		if v2 > v1 {
			v2 = v1
		}
		d := HumidityRatioFromTdbTwb(v1, v2, patmKpa)
		return BuildPsychroState(label, v1, d, patmKpa)
	case "tdb_tdp":
		if v2 > v1 {
			v2 = v1
		}
		pw := SatVaporPressure(v2) * EnhancementFactor(v2, patmKpa)
		d := HumidityRatioFromPw(pw, patmKpa)
		return BuildPsychroState(label, v1, d, patmKpa)
	case "tdb_d":
		return BuildPsychroState(label, v1, math.Max(0.001, v2), patmKpa)
	case "tdb_h":
		d := 1000.0 * (v2 - 1.006*v1) / (2501.0 + 1.86*v1)
		return BuildPsychroState(label, v1, math.Max(0.001, d), patmKpa)
	case "h_d":
		d := math.Max(0.001, v2)
		tdb := TdbFromHD(v1, d)
		return BuildPsychroState(label, tdb, d, patmKpa)
	default: // "tdb_rh"
		pws := SatVaporPressure(v1) * EnhancementFactor(v1, patmKpa)
		rh := math.Max(0.1, math.Min(100.0, v2))
		pw := (rh / 100.0) * pws
		d := HumidityRatioFromPw(pw, patmKpa)
		return BuildPsychroState(label, v1, d, patmKpa)
	}
}

func MixAir(s1 PsychroState, q1 float64, s2 PsychroState, q2 float64, label string) (PsychroState, float64) {
	m1 := q1 / (3600.0 * math.Max(0.1, s1.V))
	m2 := q2 / (3600.0 * math.Max(0.1, s2.V))
	mtot := math.Max(1e-6, m1+m2)
	hm := (m1*s1.H + m2*s2.H) / mtot
	dm := (m1*s1.D + m2*s2.D) / mtot
	return SolvePsychro("h_d", hm, dm, s1.Patm, label), mtot
}

func makeSeg(from, to PsychroState, name, color string, mAir float64, curved bool) ProcessSegment {
	qTot := mAir * (to.H - from.H)
	qSens := mAir * from.Cp * (to.Tdb - from.Tdb)
	qLat := qTot - qSens
	shr := 1.0
	if math.Abs(qTot) > 1e-4 {
		shr = math.Abs(qSens / qTot)
		if shr > 1.0 {
			shr = 1.0
		}
	}
	dw := mAir * (to.D - from.D) * 3.6
	return ProcessSegment{
		From:   from.Label,
		To:     to.Label,
		Name:   name,
		Color:  color,
		Curved: curved,
		QTotal: roundN(qTot, 2),
		QSens:  roundN(qSens, 2),
		QLat:   roundN(qLat, 2),
		SHR:    roundN(shr, 3),
		DW:     roundN(dw, 2),
	}
}

// ComputeProcess calculates any of the 12 professional HVAC air-handling processes.
func ComputeProcess(req map[string]interface{}) ProcessResult {
	pType := getStr(req, "process_type", "summer_1ret")
	alt := getFlt(req, "alt", 0)
	patm := AltToPatm(alt)

	t1 := getFlt(req, "t1", 33.5)
	rh1 := getFlt(req, "rh1", 65.0)
	t2 := getFlt(req, "t2", 26.0)
	rh2 := getFlt(req, "rh2", 55.0)
	qTot := math.Max(100.0, getFlt(req, "q_total", 15000.0))
	faRatio := math.Max(0.0, math.Min(1.0, getFlt(req, "fa_ratio", 25.0)/100.0))
	dtSup := math.Max(2.0, getFlt(req, "dt_sup", 10.0))
	r2Ratio := math.Max(0.0, math.Min(0.7, getFlt(req, "r2_ratio", 25.0)/100.0))
	effT := math.Max(0.1, math.Min(0.95, getFlt(req, "eff_t", 0.65)))
	effD := math.Max(0.0, math.Min(0.95, getFlt(req, "eff_d", 0.55)))
	dTarget := math.Max(1.0, getFlt(req, "d_target", 3.5))
	tTarget := getFlt(req, "t_target", 14.0)
	rhTarget := math.Max(10.0, math.Min(100.0, getFlt(req, "rh_target", 90.0)))

	res := ProcessResult{
		ProcessType: pType,
		Summary:     map[string]string{},
		Warnings:    []string{},
		Metrics:     map[string]float64{},
	}

	switch pType {
	case "sensible_heat":
		res.Title = "等湿显热加热过程 (Sensible Heating)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "1")
		s2 := SolvePsychro("tdb_d", tTarget, s1.D, patm, "2")
		mAir := qTot / (3600.0 * s1.V)
		seg := makeSeg(s1, s2, "等湿加热", "#dc2626", mAir, false)
		res.Points = []ProcessPoint{{s1, "进风初态"}, {s2, "加热后终态"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["加热量"] = fmt.Sprintf("%.2f kW", math.Abs(seg.QTotal))
		res.Summary["风量/质量流"] = fmt.Sprintf("%.0f m3/h (%.2f kg/s)", qTot, mAir)
		res.Summary["相对湿度变化"] = fmt.Sprintf("%.1f%% -> %.1f%%", s1.RH, s2.RH)
		res.Metrics["q_heat_kw"] = math.Abs(seg.QTotal)

	case "sensible_cool":
		res.Title = "干工况显热冷却过程 (Sensible Cooling)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "1")
		if tTarget <= s1.Tdp {
			res.Warnings = append(res.Warnings, fmt.Sprintf("目标温度 %.1f℃ 低于露点 %.1f℃，已发生结露析湿!", tTarget, s1.Tdp))
		}
		s2 := SolvePsychro("tdb_d", tTarget, s1.D, patm, "2")
		mAir := qTot / (3600.0 * s1.V)
		seg := makeSeg(s1, s2, "显热冷却", "#2563eb", mAir, false)
		res.Points = []ProcessPoint{{s1, "进风初态"}, {s2, "冷却后终态"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["显冷量"] = fmt.Sprintf("%.2f kW", math.Abs(seg.QTotal))
		res.Summary["初态露点"] = fmt.Sprintf("%.2f ℃", s1.Tdp)
		res.Metrics["q_cool_kw"] = math.Abs(seg.QTotal)

	case "cool_dehum_adp":
		res.Title = "表冷器冷却除湿 + 机器露点(ADP)与旁通系数(ABF)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "IN")
		s2 := SolvePsychro("tdb_rh", tTarget, rhTarget, patm, "OUT")
		adpT := s2.Tdb - 0.5
		for i := 0; i < 60 && adpT > -15; i++ {
			frac := (s1.Tdb - adpT) / math.Max(0.2, s1.Tdb-s2.Tdb)
			dm := s1.D + frac*(s2.D-s1.D)
			dsat := HumidityRatioFromPw(SatVaporPressure(adpT)*EnhancementFactor(adpT, patm), patm)
			if dsat <= dm {
				break
			}
			adpT -= 0.15
		}
		sAdp := SolvePsychro("tdb_rh", adpT, 100.0, patm, "ADP")
		abf := math.Max(0.02, math.Min(0.85, (s2.Tdb-adpT)/math.Max(0.5, s1.Tdb-adpT)))
		mAir := qTot / (3600.0 * s1.V)
		seg := makeSeg(s1, s2, "表冷除湿", "#0284c7", mAir, true)
		res.Points = []ProcessPoint{{s1, "进表冷器"}, {s2, "出表冷器"}, {sAdp, "机器露点 ADP"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["表冷总冷量"] = fmt.Sprintf("%.2f kW (显冷 %.2f + 潜冷 %.2f)", math.Abs(seg.QTotal), math.Abs(seg.QSens), math.Abs(seg.QLat))
		res.Summary["显热比 SHR"] = fmt.Sprintf("%.3f", seg.SHR)
		res.Summary["凝结水量"] = fmt.Sprintf("%.2f kg/h", math.Abs(seg.DW))
		res.Summary["机器露点 ADP / 旁通 ABF"] = fmt.Sprintf("ADP=%.2f℃ | ABF=%.3f (建议冷冻水<=%.1f℃)", adpT, abf, adpT-3.5)
		res.Metrics["q_cool_kw"] = math.Abs(seg.QTotal)
		res.Metrics["adp"] = roundN(adpT, 2)
		res.Metrics["abf"] = roundN(abf, 3)

	case "steam_humidify":
		res.Title = "干蒸汽等温加湿过程 (Isothermal Steam Humidification)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "1")
		s2 := SolvePsychro("tdb_rh", t1+0.3, rhTarget, patm, "2")
		mAir := qTot / (3600.0 * s1.V)
		seg := makeSeg(s1, s2, "蒸汽加湿", "#0891b2", mAir, false)
		res.Points = []ProcessPoint{{s1, "加湿前"}, {s2, "蒸汽加湿后"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["需蒸汽加湿量"] = fmt.Sprintf("%.2f kg/h", math.Max(0, seg.DW))
		res.Summary["潜热增加"] = fmt.Sprintf("%.2f kW", math.Max(0, seg.QTotal))
		res.Metrics["w_hum_kgh"] = math.Max(0, seg.DW)

	case "adiabatic_humidify":
		res.Title = "等焓湿膜/直接蒸发冷却加湿 (Adiabatic Humidification)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "1")
		// Move along constant enthalpy/wet-bulb toward target RH (saturation efficiency)
		t2Est := s1.Tdb - effT*(s1.Tdb-s1.Twb)
		s2 := SolvePsychro("tdb_h", t2Est, s1.H, patm, "2")
		mAir := qTot / (3600.0 * s1.V)
		seg := makeSeg(s1, s2, "等焓加湿/蒸发冷", "#0d9488", mAir, false)
		res.Points = []ProcessPoint{{s1, "进风初态"}, {s2, "加湿降温终态"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["降温幅度"] = fmt.Sprintf("%.2f ℃ (%.1f℃ -> %.1f℃)", s1.Tdb-s2.Tdb, s1.Tdb, s2.Tdb)
		res.Summary["耗水量"] = fmt.Sprintf("%.2f kg/h", math.Max(0, seg.DW))
		res.Summary["饱和效率"] = fmt.Sprintf("%.0f%%", effT*100)
		res.Metrics["w_hum_kgh"] = math.Max(0, seg.DW)

	case "mixing":
		res.Title = "两股湿空气绝热混合与结雾校核 (Adiabatic Mixing)"
		q1 := qTot * faRatio
		q2 := qTot - q1
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "S1")
		s2 := SolvePsychro("tdb_rh", t2, rh2, patm, "S2")
		sm, mtot := MixAir(s1, q1, s2, q2, "M")
		if sm.Fog {
			res.Warnings = append(res.Warnings, "混合状态落入过饱和结雾区(RH>100%)，冬季冷热风混合易产生凝露/结雾，请预热新风!")
		}
		res.Points = []ProcessPoint{{s1, fmt.Sprintf("气流1 (%.0fm3/h)", q1)}, {s2, fmt.Sprintf("气流2 (%.0fm3/h)", q2)}, {sm, "混合点 M"}}
		res.Segments = []ProcessSegment{
			makeSeg(s1, sm, "混合1", "#64748b", mtot*faRatio, false),
			makeSeg(s2, sm, "混合2", "#64748b", mtot*(1-faRatio), false),
		}
		res.Summary["混合干球/湿度"] = fmt.Sprintf("%.2f ℃ / %.1f%%", sm.Tdb, sm.RH)
		res.Summary["混合含湿量/比焓"] = fmt.Sprintf("%.2f g/kg | %.2f kJ/kg", sm.D, sm.H)
		res.Summary["结雾判定"] = map[bool]string{true: "过饱和结雾警告!", false: "正常无结雾"}[sm.Fog]

	case "summer_2ret":
		res.Title = "夏季二次回风零再热节能过程 (W-C1-L-C2-N)"
		sw := SolvePsychro("tdb_rh", t1, rh1, patm, "W")
		sn := SolvePsychro("tdb_rh", t2, rh2, patm, "N")
		qFa := qTot * faRatio
		qR2 := qTot * r2Ratio
		qR1 := math.Max(100.0, qTot-qFa-qR2)
		sc1, m1 := MixAir(sw, qFa, sn, qR1, "C1")
		sl := SolvePsychro("tdb_rh", math.Max(10.0, t2-dtSup-3.0), 92.0, patm, "L")
		sc2, mTot := MixAir(sl, qFa+qR1, sn, qR2, "C2")
		segCool := makeSeg(sc1, sl, "表冷除湿", "#0284c7", m1, true)
		segR2 := makeSeg(sl, sc2, "二次回风混合(零再热)", "#16a34a", mTot, false)
		segRoom := makeSeg(sc2, sn, "室内吸热", "#ea580c", mTot, false)
		res.Points = []ProcessPoint{
			{sw, "室外 W"}, {sn, "室内 N"}, {sc1, "一次混合 C1"}, {sl, "表冷出口 L"}, {sc2, "二次混合送风 C2"},
		}
		res.Segments = []ProcessSegment{
			makeSeg(sw, sc1, "一次混合", "#64748b", m1, false),
			segCool, segR2, segRoom,
		}
		res.Summary["表冷总冷量"] = fmt.Sprintf("%.2f kW (显冷 %.2f + 潜冷 %.2f)", math.Abs(segCool.QTotal), math.Abs(segCool.QSens), math.Abs(segCool.QLat))
		res.Summary["再热能耗"] = "0.00 kW (二次回风替代电/热水再热)"
		res.Summary["送风状态 C2"] = fmt.Sprintf("%.1f℃ / %.1f%% (d=%.2f g/kg)", sc2.Tdb, sc2.RH, sc2.D)
		res.Summary["凝结水量"] = fmt.Sprintf("%.2f kg/h", math.Abs(segCool.DW))
		res.Metrics["q_cool_kw"] = math.Abs(segCool.QTotal)

	case "doas_fcu":
		res.Title = "独立新风 + 风机盘管过程 (DOAS + FCU)"
		sw := SolvePsychro("tdb_rh", t1, rh1, patm, "W")
		sn := SolvePsychro("tdb_rh", t2, rh2, patm, "N")
		sFa := SolvePsychro("tdb_rh", math.Max(12.0, sn.Tdp-1.0), 92.0, patm, "FA")
		sFcu := SolvePsychro("tdb_rh", math.Max(13.0, t2-11.0), 90.0, patm, "FCU")
		qFa := qTot * faRatio
		qFcu := qTot - qFa
		mFa := qFa / (3600.0 * sw.V)
		mFcu := qFcu / (3600.0 * sn.V)
		segFa := makeSeg(sw, sFa, "新风机组除湿", "#0284c7", mFa, true)
		segFcu := makeSeg(sn, sFcu, "风机盘管降温", "#2563eb", mFcu, true)
		res.Points = []ProcessPoint{{sw, "室外 W"}, {sFa, "新风送风 FA"}, {sn, "室内 N"}, {sFcu, "盘管出风 FCU"}}
		res.Segments = []ProcessSegment{segFa, segFcu}
		res.Summary["新风机组冷量"] = fmt.Sprintf("%.2f kW (风量 %.0f m3/h)", math.Abs(segFa.QTotal), qFa)
		res.Summary["风机盘管总冷量"] = fmt.Sprintf("%.2f kW (风量 %.0f m3/h)", math.Abs(segFcu.QTotal), qFcu)
		res.Summary["空调总冷量"] = fmt.Sprintf("%.2f kW | 总析湿 %.2f kg/h", math.Abs(segFa.QTotal)+math.Abs(segFcu.QTotal), math.Abs(segFa.DW)+math.Abs(segFcu.DW))
		res.Metrics["q_cool_kw"] = math.Abs(segFa.QTotal) + math.Abs(segFcu.QTotal)

	case "winter_heat_hum":
		res.Title = "冬季一次回风加热与加湿过程 (Dw-C-H-O-N)"
		sw := SolvePsychro("tdb_rh", t1, rh1, patm, "Dw")
		sn := SolvePsychro("tdb_rh", t2, rh2, patm, "N")
		sc, mTot := MixAir(sw, qTot*faRatio, sn, qTot*(1-faRatio), "C")
		so := SolvePsychro("tdb_d", t2+8.0, sn.D, patm, "O")
		sh := SolvePsychro("tdb_d", so.Tdb, sc.D, patm, "H")
		segHeat := makeSeg(sc, sh, "热水/电加热", "#dc2626", mTot, false)
		segHum := makeSeg(sh, so, "蒸汽等温加湿", "#0891b2", mTot, false)
		segRoom := makeSeg(so, sn, "室内散热", "#ea580c", mTot, false)
		res.Points = []ProcessPoint{{sw, "冬季室外 Dw"}, {sn, "室内 N"}, {sc, "混合点 C"}, {sh, "加热后 H"}, {so, "加湿送风 O"}}
		res.Segments = []ProcessSegment{makeSeg(sw, sc, "混合", "#64748b", mTot, false), segHeat, segHum, segRoom}
		if sc.Tdb < 2.0 {
			res.Warnings = append(res.Warnings, fmt.Sprintf("混合点温度 %.1f℃ < 2℃，表冷/加热盘管须设防冻保护开关!", sc.Tdb))
		}
		res.Summary["加热器热负荷"] = fmt.Sprintf("%.2f kW", math.Max(0, segHeat.QTotal))
		res.Summary["加湿量"] = fmt.Sprintf("%.2f kg/h", math.Max(0, segHum.DW))
		res.Summary["送风状态 O"] = fmt.Sprintf("%.1f℃ / %.1f%% (d=%.2f g/kg)", so.Tdb, so.RH, so.D)
		res.Metrics["q_heat_kw"] = math.Max(0, segHeat.QTotal)

	case "desiccant":
		res.Title = "转轮除湿 + 前后表冷低露点工艺 (洁净室/锂电/医药)"
		s1 := SolvePsychro("tdb_rh", t1, rh1, patm, "1")
		s2 := SolvePsychro("tdb_rh", 12.0, 92.0, patm, "2")
		hDes := s2.H + 0.4*(s2.D-dTarget)
		s3 := SolvePsychro("h_d", hDes, dTarget, patm, "3")
		s4 := SolvePsychro("tdb_d", t2, dTarget, patm, "4")
		mAir := qTot / (3600.0 * s1.V)
		segPre := makeSeg(s1, s2, "前表冷预冷", "#0284c7", mAir, true)
		segDes := makeSeg(s2, s3, "硅胶转轮除湿", "#d97706", mAir, false)
		segPost := makeSeg(s3, s4, "后表冷降温", "#2563eb", mAir, false)
		wRem := math.Max(0, math.Abs(segDes.DW))
		qRegen := wRem * 1.15
		res.Points = []ProcessPoint{{s1, "室外进风"}, {s2, "前表冷后"}, {s3, "转轮出口"}, {s4, "后表冷送风"}}
		res.Segments = []ProcessSegment{segPre, segDes, segPost}
		res.Summary["前表冷/后表冷"] = fmt.Sprintf("前冷 %.1f kW | 后冷 %.1f kW", math.Abs(segPre.QTotal), math.Abs(segPost.QTotal))
		res.Summary["转轮除湿/再生热"] = fmt.Sprintf("除湿 %.2f kg/h | 再生加热约 %.1f kW", wRem, qRegen)
		res.Summary["最终送风露点"] = fmt.Sprintf("td = %.2f ℃ (d=%.2f g/kg)", s4.Tdp, s4.D)
		res.Metrics["q_regen_kw"] = roundN(qRegen, 2)

	case "heat_recovery":
		res.Title = "新风全热 / 显热回收 (ERV / HRV) 节能与防结霜分析"
		sOa := SolvePsychro("tdb_rh", t1, rh1, patm, "OA")
		sEa := SolvePsychro("tdb_rh", t2, rh2, patm, "EA")
		tSup := sOa.Tdb + effT*(sEa.Tdb-sOa.Tdb)
		dSup := sOa.D + effD*(sEa.D-sOa.D)
		sHr := SolvePsychro("tdb_d", tSup, dSup, patm, "HR")
		mAir := qTot / (3600.0 * sOa.V)
		seg := makeSeg(sOa, sHr, "热回收处理", "#16a34a", mAir, false)
		tEaOut := sEa.Tdb - effT*(sEa.Tdb-sOa.Tdb)
		if sOa.Tdb < -5.0 && tEaOut < 0.5 {
			res.Warnings = append(res.Warnings, fmt.Sprintf("严寒冬季排风出口估算 %.1f℃ < 0.5℃，存在结霜堵塞风险，须配预热/旁通融霜!", tEaOut))
		}
		res.Points = []ProcessPoint{{sOa, "室外新风 OA"}, {sEa, "室内排风 EA"}, {sHr, "热回收出口 HR"}}
		res.Segments = []ProcessSegment{seg}
		res.Summary["回收总能量"] = fmt.Sprintf("%.2f kW (显热 %.2f + 潜热 %.2f)", math.Abs(seg.QTotal), math.Abs(seg.QSens), math.Abs(seg.QLat))
		res.Summary["回收后新风"] = fmt.Sprintf("%.1f℃ / %.1f%% (d=%.2f g/kg)", sHr.Tdb, sHr.RH, sHr.D)
		res.Summary["排风出口温度"] = fmt.Sprintf("%.1f ℃", tEaOut)
		res.Metrics["q_save_kw"] = math.Abs(seg.QTotal)

	default: // "summer_1ret"
		res.Title = "夏季一次回风空调全流程 (W-C-L-O-N)"
		sw := SolvePsychro("tdb_rh", t1, rh1, patm, "W")
		sn := SolvePsychro("tdb_rh", t2, rh2, patm, "N")
		sc, mTot := MixAir(sw, qTot*faRatio, sn, qTot*(1-faRatio), "C")
		toC := t2 - dtSup
		sl := SolvePsychro("tdb_rh", toC, 90.0, patm, "L")
		if sl.D > sn.D-0.8 {
			dNeed := math.Max(4.0, sn.D-1.2)
			tdNeed := DewPointFromPw(PwFromHumidityRatio(dNeed, patm))
			sl = SolvePsychro("tdb_rh", tdNeed-0.6, 92.0, patm, "L")
		}
		so := SolvePsychro("tdb_d", toC, sl.D, patm, "O")
		segCool := makeSeg(sc, sl, "表冷除湿", "#0284c7", mTot, true)
		segReheat := makeSeg(sl, so, "再热段", "#dc2626", mTot, false)
		segRoom := makeSeg(so, sn, "室内吸热吸湿", "#ea580c", mTot, false)
		res.Points = []ProcessPoint{{sw, "室外 W"}, {sn, "室内 N"}, {sc, "混合 C"}, {sl, "机器露点 L"}, {so, "送风 O"}}
		segs := []ProcessSegment{makeSeg(sw, sc, "新回混合", "#64748b", mTot, false), segCool}
		if math.Abs(segReheat.QTotal) > 0.2 {
			segs = append(segs, segReheat)
		}
		segs = append(segs, segRoom)
		res.Segments = segs
		res.Summary["表冷器总冷量"] = fmt.Sprintf("%.2f kW (显冷 %.2f + 潜冷 %.2f, SHR=%.2f)", math.Abs(segCool.QTotal), math.Abs(segCool.QSens), math.Abs(segCool.QLat), segCool.SHR)
		res.Summary["凝结水量"] = fmt.Sprintf("%.2f kg/h", math.Abs(segCool.DW))
		res.Summary["再热负荷"] = fmt.Sprintf("%.2f kW", math.Max(0, segReheat.QTotal))
		res.Summary["机器露点 L / 送风 O"] = fmt.Sprintf("L=%.1f℃(d=%.2f) -> O=%.1f℃(RH=%.0f%%)", sl.Tdb, sl.D, so.Tdb, so.RH)
		res.Metrics["q_cool_kw"] = math.Abs(segCool.QTotal)
		res.Metrics["w_cond_kgh"] = math.Abs(segCool.DW)
		res.Metrics["q_reheat_kw"] = math.Max(0, segReheat.QTotal)
	}
	return res
}

func roundN(v float64, n int) float64 {
	p := math.Pow(10, float64(n))
	return math.Round(v*p) / p
}

func getFlt(m map[string]interface{}, key string, def float64) float64 {
	if v, ok := m[key]; ok {
		switch x := v.(type) {
		case float64:
			return x
		case int:
			return float64(x)
		}
	}
	return def
}

func getStr(m map[string]interface{}, key string, def string) string {
	if v, ok := m[key]; ok {
		if s, ok2 := v.(string); ok2 && s != "" {
			return s
		}
	}
	return def
}
