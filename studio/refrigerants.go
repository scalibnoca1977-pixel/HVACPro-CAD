package main

import "math"

// RefrigerantSpec holds engineering thermodynamic correlation parameters for
// 10 mainstream HVAC/R refrigerants (Antoine vapor pressure + enthalpy dome).
type RefrigerantSpec struct {
	Code    string  `json:"code"`
	Name    string  `json:"name"`
	Safety  string  `json:"safety"`  // ASHRAE 34 safety group (A1, A2L, A3, B2L)
	ODP     float64 `json:"odp"`
	GWP     int     `json:"gwp"`
	Tc      float64 `json:"tc_c"`    // Critical temperature (C)
	Pc      float64 `json:"pc_kpa"`  // Critical pressure (kPa)
	Tb      float64 `json:"tb_c"`    // Normal boiling point (C)
	MolarM  float64 `json:"molar_m"` // g/mol
	AntA    float64 `json:"-"`       // log10(P_kPa) = A - B / (T_C + C)
	AntB    float64 `json:"-"`
	AntC    float64 `json:"-"`
	Hfg0    float64 `json:"-"`       // Latent heat at 0 C (kJ/kg)
	CpLiq   float64 `json:"-"`       // Saturated liquid Cp (kJ/kg*K)
	CpVap   float64 `json:"-"`       // Vapor Cp (kJ/kg*K)
	Gamma   float64 `json:"-"`       // Isentropic exponent k = Cp/Cv
	Limit   float64 `json:"limit_kgm3"` // Practical safety concentration limit (kg/m3)
}

var Refrigerants = []RefrigerantSpec{
	{"R410A", "近共沸混合工质 (多联机/热泵主流)", "A1", 0.0, 2088, 71.36, 4901, -51.4, 72.58, 6.279, 810.3, 240.0, 221.3, 1.52, 1.05, 1.18, 0.44},
	{"R32", "二氟甲烷 (新一代低GWP环保冷媒)", "A2L", 0.0, 675, 78.11, 5782, -51.7, 52.02, 6.298, 813.0, 240.0, 315.4, 1.75, 1.18, 1.24, 0.061},
	{"R134a", "四氟乙烷 (离心机/螺杆机/汽车空调)", "A1", 0.0, 1430, 101.06, 4059, -26.1, 102.03, 6.250, 908.0, 240.0, 198.6, 1.34, 0.89, 1.12, 0.25},
	{"R407C", "非共沸混合工质 (R22替代冷媒)", "A1", 0.0, 1774, 86.03, 4630, -43.6, 86.20, 6.328, 879.0, 240.0, 208.5, 1.44, 0.96, 1.15, 0.31},
	{"R22", "二氟一氯甲烷 (老旧改造校核参考)", "A1", 0.055, 1810, 96.15, 4990, -40.8, 86.47, 6.118, 821.2, 240.0, 205.2, 1.18, 0.72, 1.18, 0.30},
	{"R290", "丙烷 (超低GWP天然碳氢制冷剂)", "A3", 0.0, 3, 96.74, 4251, -42.1, 44.10, 5.898, 773.2, 240.0, 374.5, 2.52, 1.67, 1.14, 0.008},
	{"R717", "氨 (大型工业制冷/冷库首选)", "B2L", 0.0, 0, 132.25, 11333, -33.3, 17.03, 6.545, 939.0, 240.0, 1262.0, 4.62, 2.15, 1.30, 0.00035},
	{"R744", "二氧化碳 (跨临界热泵/复叠冷库)", "A1", 0.0, 1, 30.98, 7377, -78.4, 44.01, 6.356, 674.0, 240.0, 234.5, 2.40, 1.25, 1.30, 0.07},
	{"R1234yf", "HFO超低GWP工质 (热泵/车用)", "A2L", 0.0, 4, 94.70, 3382, -29.5, 114.04, 6.060, 854.5, 240.0, 163.3, 1.31, 0.91, 1.10, 0.058},
	{"R1233zd", "低压离心式冷水机组环保冷媒", "A1", 0.0003, 1, 166.45, 3624, 18.3, 130.50, 6.255, 1098.0, 240.0, 204.2, 1.22, 0.82, 1.09, 0.12},
}

func FindRefrigerant(code string) RefrigerantSpec {
	for _, r := range Refrigerants {
		if r.Code == code {
			return r
		}
	}
	return Refrigerants[0]
}

func (r RefrigerantSpec) SatPressureKpa(tC float64) float64 {
	if tC > r.Tc-0.5 {
		return r.Pc
	}
	return math.Pow(10.0, r.AntA-r.AntB/(tC+r.AntC))
}

func (r RefrigerantSpec) SatLiquidEnthalpy(tC float64) float64 {
	// IIR convention: hf(0 C) = 200.0 kJ/kg
	return 200.0 + r.CpLiq*tC + 0.0022*tC*tC
}

func (r RefrigerantSpec) SatVaporEnthalpy(tC float64) float64 {
	if tC >= r.Tc {
		return r.SatLiquidEnthalpy(r.Tc)
	}
	// Watson-style latent heat decay toward critical point
	tr := math.Max(0.001, (r.Tc-tC)/(r.Tc-0.0))
	hfg := r.Hfg0 * math.Pow(tr, 0.38)
	return r.SatLiquidEnthalpy(tC) + hfg
}

type CyclePoint struct {
	ID   string  `json:"id"`
	Name string  `json:"name"`
	T    float64 `json:"t_c"`
	P    float64 `json:"p_kpa"`
	H    float64 `json:"h_kjkg"`
}

type DomePoint struct {
	T  float64 `json:"t_c"`
	P  float64 `json:"p_kpa"`
	Hf float64 `json:"hf"`
	Hg float64 `json:"hg"`
}

type CycleResult struct {
	Ref       RefrigerantSpec `json:"refrigerant"`
	Dome      []DomePoint     `json:"dome"`
	Cycle     []CyclePoint    `json:"cycle"`
	Tevap     float64         `json:"t_evap"`
	Tcond     float64         `json:"t_cond"`
	Pevap     float64         `json:"p_evap_kpa"`
	Pcond     float64         `json:"p_cond_kpa"`
	PRatio    float64         `json:"p_ratio"`
	Tdis      float64         `json:"t_discharge"`
	Qevap     float64         `json:"q_evap_kjkg"`
	Wcomp     float64         `json:"w_comp_kjkg"`
	Qcond     float64         `json:"q_cond_kjkg"`
	COPCool   float64         `json:"cop_cool"`
	COPHeat   float64         `json:"cop_heat"`
	MassFlow  float64         `json:"mass_flow_kgs"`
	PowerKw   float64         `json:"power_kw"`
}

func ComputeVaporCycle(code string, tEvap, tCond, superheat, subcool, etaIsen, capKw float64) CycleResult {
	r := FindRefrigerant(code)
	if tCond >= r.Tc-2 {
		tCond = r.Tc - 2
	}
	if tEvap >= tCond-5 {
		tEvap = tCond - 5
	}
	if etaIsen < 0.4 || etaIsen > 0.95 {
		etaIsen = 0.78
	}
	if capKw <= 0 {
		capKw = 100.0
	}

	pEvap := r.SatPressureKpa(tEvap)
	pCond := r.SatPressureKpa(tCond)
	pRatio := pCond / math.Max(1.0, pEvap)

	// State 1: Evaporator outlet (superheated suction)
	t1 := tEvap + superheat
	h1 := r.SatVaporEnthalpy(tEvap) + r.CpVap*superheat

	// State 2: Real-gas isentropic compressor work w_s = Z * (k/(k-1)) * (R/M) * T1 * (Pr^((k-1)/k) - 1)
	zComp := 0.85
	rSpec := 8.3145 / math.Max(10.0, r.MolarM) // kJ/(kg*K)
	expK := (r.Gamma - 1.0) / r.Gamma
	wIsen := zComp * (r.Gamma / (r.Gamma - 1.0)) * rSpec * (t1 + 273.15) * (math.Pow(pRatio, expK) - 1.0)
	if wIsen < 2.0 {
		wIsen = 2.0
	}
	wReal := wIsen / etaIsen
	h2 := h1 + wReal
	t2 := math.Max(tCond+5.0, tCond+(h2-r.SatVaporEnthalpy(tCond))/math.Max(0.45, r.CpVap))

	// State 3: Condenser outlet (subcooled liquid)
	t3 := tCond - subcool
	h3 := r.SatLiquidEnthalpy(tCond) - r.CpLiq*subcool

	// State 4: Expansion valve outlet (isenthalpic throttling)
	h4 := h3
	t4 := tEvap

	qEvap := math.Max(1.0, h1-h4)
	qCond := h2 - h3
	copCool := qEvap / math.Max(0.1, wReal)
	copHeat := qCond / math.Max(0.1, wReal)
	mFlow := capKw / qEvap
	powerKw := mFlow * wReal

	// Build saturation dome curve
	dome := make([]DomePoint, 0, 50)
	tStart := math.Max(-45.0, r.Tb-10.0)
	tEnd := r.Tc - 0.5
	steps := 44
	for i := 0; i <= steps; i++ {
		t := tStart + float64(i)*(tEnd-tStart)/float64(steps)
		dome = append(dome, DomePoint{
			T:  roundN(t, 2),
			P:  roundN(r.SatPressureKpa(t), 2),
			Hf: roundN(r.SatLiquidEnthalpy(t), 2),
			Hg: roundN(r.SatVaporEnthalpy(t), 2),
		})
	}

	return CycleResult{
		Ref:   r,
		Dome:  dome,
		Cycle: []CyclePoint{
			{"1", "压缩机吸气(过热)", roundN(t1, 1), roundN(pEvap, 1), roundN(h1, 2)},
			{"2", "压缩机排气(高温高压)", roundN(t2, 1), roundN(pCond, 1), roundN(h2, 2)},
			{"3", "冷凝器出口(过冷液)", roundN(t3, 1), roundN(pCond, 1), roundN(h3, 2)},
			{"4", "节流阀后(气液两相)", roundN(t4, 1), roundN(pEvap, 1), roundN(h4, 2)},
		},
		Tevap:    roundN(tEvap, 1),
		Tcond:    roundN(tCond, 1),
		Pevap:    roundN(pEvap, 1),
		Pcond:    roundN(pCond, 1),
		PRatio:   roundN(pRatio, 2),
		Tdis:     roundN(t2, 1),
		Qevap:    roundN(qEvap, 2),
		Wcomp:    roundN(wReal, 2),
		Qcond:    roundN(qCond, 2),
		COPCool:  roundN(copCool, 2),
		COPHeat:  roundN(copHeat, 2),
		MassFlow: roundN(mFlow, 4),
		PowerKw:  roundN(powerKw, 2),
	}
}
