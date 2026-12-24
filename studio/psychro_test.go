package main

import (
	"math"
	"strings"
	"testing"
)

func TestPsychroHylandWexlerBenchmarks(t *testing.T) {
	// ASHRAE Fundamentals sea-level benchmark: 25 C, 50% RH, 101.325 kPa
	// Reference: Pws=3.1698 kPa, d~9.92 g/kg, h~50.36 kJ/kg, twb~17.9 C, tdp~13.85 C, v~0.858 m3/kg
	st := SolvePsychro("tdb_rh", 25.0, 50.0, 101.325, "N")
	if math.Abs(st.D-9.92) > 0.15 {
		t.Fatalf("25C/50%%RH d expected ~9.92, got %.3f", st.D)
	}
	if math.Abs(st.H-50.36) > 0.35 {
		t.Fatalf("25C/50%%RH h expected ~50.36, got %.3f", st.H)
	}
	if math.Abs(st.Twb-17.9) > 0.25 {
		t.Fatalf("25C/50%%RH twb expected ~17.9, got %.3f", st.Twb)
	}
	if math.Abs(st.Tdp-13.85) > 0.25 {
		t.Fatalf("25C/50%%RH tdp expected ~13.85, got %.3f", st.Tdp)
	}

	// Cross-mode consistency: solving via tdb_twb should reproduce same d and RH
	st2 := SolvePsychro("tdb_twb", 25.0, st.Twb, 101.325, "N2")
	if math.Abs(st2.RH-50.0) > 0.4 {
		t.Fatalf("tdb_twb roundtrip RH expected ~50, got %.2f", st2.RH)
	}

	// High-altitude Lhasa (3650m): Patm ~ 64.5 kPa -> d at 24.2C/50%RH is much higher than sea level
	patmLhasa := AltToPatm(3650)
	if math.Abs(patmLhasa-64.5) > 0.6 {
		t.Fatalf("Lhasa 3650m patm expected ~64.5 kPa, got %.2f", patmLhasa)
	}
	stLhasa := SolvePsychro("tdb_rh", 24.2, 50.0, patmLhasa, "Lhasa")
	if stLhasa.D < 14.5 {
		t.Fatalf("Lhasa 3650m d should be elevated (>14.5 g/kg), got %.2f", stLhasa.D)
	}
}

func TestAll12AirHandlingProcesses(t *testing.T) {
	modes := []string{
		"sensible_heat", "sensible_cool", "cool_dehum_adp",
		"steam_humidify", "adiabatic_humidify", "mixing",
		"summer_1ret", "summer_2ret", "doas_fcu",
		"winter_heat_hum", "desiccant", "heat_recovery",
	}
	for _, m := range modes {
		res := ComputeProcess(map[string]interface{}{
			"process_type": m,
			"alt":          0.0,
			"t1":           33.5,
			"rh1":          65.0,
			"t2":           26.0,
			"rh2":          55.0,
			"q_total":      15000.0,
			"fa_ratio":     25.0,
			"dt_sup":       10.0,
			"t_target":     14.0,
			"rh_target":    90.0,
		})
		if len(res.Points) < 2 || len(res.Segments) < 1 {
			t.Fatalf("process %s returned insufficient points/segments", m)
		}
	}
}

func TestDXFExportValidity(t *testing.T) {
	proc := ComputeProcess(map[string]interface{}{"process_type": "summer_1ret"})
	for _, coord := range []string{"gb_id", "ashrae"} {
		raw := string(ExportPsychroDXF(coord, 500, true, true, &proc))
		if !strings.Contains(raw, "AC1009") || !strings.Contains(raw, "LTYPE") || !strings.Contains(raw, "DASHED") ||
			!strings.Contains(raw, "ENTITIES") || !strings.Contains(raw, "\nLINE\n") || !strings.HasSuffix(raw, "EOF\n") {
			t.Fatalf("DXF export for %s missing required strict R12 sections", coord)
		}
		if strings.Contains(raw, "LWPOLYLINE") {
			t.Fatalf("DXF export for %s must not contain invalid AC1009 LWPOLYLINE", coord)
		}
	}
}

func TestRefrigerantsAndHydraulics(t *testing.T) {
	cyc := ComputeVaporCycle("R410A", 5.0, 45.0, 5.0, 5.0, 0.78, 100.0)
	if cyc.COPCool < 3.0 || cyc.COPCool > 7.0 {
		t.Fatalf("R410A 5/45C COP expected 3.0~7.0, got %.2f", cyc.COPCool)
	}
	if len(cyc.Dome) < 40 {
		t.Fatalf("Expected >=40 dome curve points")
	}
	duct := CalcDuct(5000, "RECT", 800, 400, 20, 3.0)
	if math.Abs(duct.V-4.34) > 0.05 {
		t.Fatalf("Duct velocity expected ~4.34 m/s, got %.2f", duct.V)
	}
	therm := CalcWallThermal([]ThermalLayer{
		{Name: "AAC", Thick: 200, Lambda: 0.22},
		{Name: "XPS", Thick: 60, Lambda: 0.030},
	}, 20, -10, 55)
	if therm["pass"] != true {
		t.Fatalf("Insulated wall should pass condensation check")
	}
}
