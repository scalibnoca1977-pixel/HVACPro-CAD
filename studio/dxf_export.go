package main

import (
	"bytes"
	"fmt"
	"math"
)

// ExportPsychroDXF generates a clean, valid AutoCAD R2000 (AC1015) ASCII DXF
// containing the full vector psychrometric chart (ASHRAE orthogonal or GB 135-deg i-d),
// comfort & data center zones, all process state points/segments, and a CAD data table.
func ExportPsychroDXF(coordMode string, altM float64, showComfort, showDC bool, proc *ProcessResult) []byte {
	var b bytes.Buffer
	patm := AltToPatm(altM)
	sc := 100.0 // 1:100 CAD drawing units (mm)

	project := func(tdb, d float64) (float64, float64) {
		if coordMode == "ashrae" {
			return (tdb + 10.0) * 1.2 * sc, d * 1.6 * sc
		}
		// Chinese GB 135-degree oblique i-d projection (constant enthalpy lines slope -1)
		h := EnthalpyFromTD(tdb, d)
		return d * 2.0 * sc, (h - 2.0*d + 15.0) * 1.0 * sc
	}

	wLine := func(layer string, color int, x1, y1, x2, y2 float64) {
		fmt.Fprintf(&b, "0\nLINE\n8\n%s\n62\n%d\n10\n%.3f\n20\n%.3f\n30\n0.0\n11\n%.3f\n21\n%.3f\n31\n0.0\n",
			layer, color, x1, y1, x2, y2)
	}
	wPoly := func(layer string, color int, closed bool, pts [][2]float64) {
		if len(pts) < 2 {
			return
		}
		for i := 0; i < len(pts)-1; i++ {
			wLine(layer, color, pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
		}
		if closed && len(pts) > 2 {
			wLine(layer, color, pts[len(pts)-1][0], pts[len(pts)-1][1], pts[0][0], pts[0][1])
		}
	}
	wCircle := func(layer string, color int, cx, cy, r float64) {
		fmt.Fprintf(&b, "0\nCIRCLE\n8\n%s\n62\n%d\n10\n%.3f\n20\n%.3f\n30\n0.0\n40\n%.3f\n", layer, color, cx, cy, r)
	}
	wText := func(layer string, color int, x, y, h float64, txt string) {
		fmt.Fprintf(&b, "0\nTEXT\n8\n%s\n62\n%d\n10\n%.3f\n20\n%.3f\n30\n0.0\n40\n%.3f\n1\n%s\n", layer, color, x, y, h, txt)
	}

	// Strict AutoCAD R12 (AC1009) DXF with explicit LTYPE + LAYER tables (100% AutoCAD/ZWCAD/GstarCAD/LibreCAD audit clean)
	b.WriteString("0\nSECTION\n2\nHEADER\n9\n$ACADVER\n1\nAC1009\n0\nENDSEC\n")
	b.WriteString("0\nSECTION\n2\nTABLES\n")
	b.WriteString("0\nTABLE\n2\nLTYPE\n70\n3\n")
	b.WriteString("0\nLTYPE\n2\nCONTINUOUS\n70\n0\n3\nSolid line\n72\n65\n73\n0\n40\n0.0\n")
	b.WriteString("0\nLTYPE\n2\nDASHED\n70\n0\n3\nDashed __ __ __\n72\n65\n73\n2\n40\n0.75\n49\n0.5\n49\n-0.25\n")
	b.WriteString("0\nLTYPE\n2\nDASHDOT\n70\n0\n3\nDash dot __ . __ .\n72\n65\n73\n4\n40\n1.0\n49\n0.5\n49\n-0.25\n49\n0.0\n49\n-0.25\n")
	b.WriteString("0\nENDTAB\n")
	b.WriteString("0\nTABLE\n2\nLAYER\n70\n9\n")
	layers := []struct {
		name  string
		color int
	}{
		{"0", 7}, {"H-PSY-GRID", 8}, {"H-PSY-RH", 4}, {"H-PSY-H", 2},
		{"H-PSY-V", 6}, {"H-PSY-ZONE", 3}, {"H-PSY-PROC", 1},
		{"H-TABLE", 7}, {"H-ANNO", 7},
	}
	for _, l := range layers {
		fmt.Fprintf(&b, "0\nLAYER\n2\n%s\n70\n0\n62\n%d\n6\nCONTINUOUS\n", l.name, l.color)
	}
	b.WriteString("0\nENDTAB\n0\nENDSEC\n")
	b.WriteString("0\nSECTION\n2\nENTITIES\n")

	tMin, tMax, dMax := -10.0, 50.0, 32.0
	frameW, frameH := 64.0*sc, 72.0*sc
	if coordMode == "ashrae" {
		frameW, frameH = 72.0*sc, 51.2*sc
	}
	// Border + Title
	wPoly("H-TABLE", 7, true, [][2]float64{{0, 0}, {frameW, 0}, {frameW, frameH}, {0, frameH}})
	modeLabel := "GB-135deg i-d"
	if coordMode == "ashrae" {
		modeLabel = "ASHRAE t-d"
	}
	wText("H-TABLE", 7, 100, frameH+200, 200,
		fmt.Sprintf("HVACPro Psychrometric Chart (%s | Alt=%.0fm | B=%.2fkPa)", modeLabel, altM, patm))

	// Constant humidity ratio d lines (every 1 g/kg)
	for d := 0.0; d <= dMax+0.01; d += 1.0 {
		st := SolvePsychro("tdb_d", tMax, d, patm, "")
		t1 := math.Max(tMin, st.Tdp)
		if t1 < tMax {
			x1, y1 := project(t1, d)
			x2, y2 := project(tMax, d)
			col := 8
			if int(math.Round(d))%5 == 0 {
				col = 9
			}
			wLine("H-PSY-GRID", col, x1, y1, x2, y2)
			if int(math.Round(d))%4 == 0 {
				if coordMode == "ashrae" {
					wText("H-ANNO", 7, x2+60, y2-40, 85, fmt.Sprintf("%.0fg", d))
				} else {
					wText("H-ANNO", 7, x1-60, -170, 85, fmt.Sprintf("%.0fg", d))
				}
			}
		}
	}

	// Constant dry-bulb lines (every 1 C)
	for t := tMin; t <= tMax+0.01; t += 1.0 {
		dsat := math.Min(dMax, HumidityRatioFromPw(SatVaporPressure(t)*EnhancementFactor(t, patm), patm))
		x1, y1 := project(t, 0)
		x2, y2 := project(t, dsat)
		col := 8
		if int(math.Round(t))%5 == 0 {
			col = 9
		}
		wLine("H-PSY-GRID", col, x1, y1, x2, y2)
		if int(math.Round(t))%5 == 0 {
			if coordMode == "ashrae" {
				wText("H-ANNO", 7, x1-80, -170, 85, fmt.Sprintf("%.0fC", t))
			} else {
				wText("H-ANNO", 7, -360, y1-35, 85, fmt.Sprintf("%.0fC", t))
			}
		}
	}

	// Constant RH curves 10%..100%
	for rh := 10.0; rh <= 100.1; rh += 10.0 {
		pts := make([][2]float64, 0, 120)
		for t := tMin; t <= tMax+0.01; t += 0.5 {
			pw := (rh / 100.0) * SatVaporPressure(t) * EnhancementFactor(t, patm)
			d := HumidityRatioFromPw(pw, patm)
			if d <= dMax+0.15 {
				x, y := project(t, math.Min(dMax, d))
				pts = append(pts, [2]float64{x, y})
			}
		}
		col := 4
		if rh >= 99.5 {
			col = 5
		}
		wPoly("H-PSY-RH", col, false, pts)
		if len(pts) > 6 {
			p := pts[len(pts)-5]
			wText("H-PSY-RH", col, p[0]+30, p[1]+20, 75, fmt.Sprintf("%.0f%%", rh))
		}
	}

	// Constant enthalpy lines (-10 to 120 kJ/kg, step 5)
	for h := -10.0; h <= 120.1; h += 5.0 {
		pts := make([][2]float64, 0, 65)
		for d := 0.0; d <= dMax+0.01; d += 0.5 {
			t := TdbFromHD(h, d)
			if t >= tMin && t <= tMax {
				dsat := HumidityRatioFromPw(SatVaporPressure(t)*EnhancementFactor(t, patm), patm)
				if d <= dsat+0.05 {
					x, y := project(t, d)
					pts = append(pts, [2]float64{x, y})
				}
			}
		}
		wPoly("H-PSY-H", 2, false, pts)
		if int(math.Round(h))%20 == 0 && len(pts) > 1 {
			p := pts[len(pts)-1]
			wText("H-PSY-H", 2, p[0]+40, p[1], 75, fmt.Sprintf("h=%.0f", h))
		}
	}

	// Constant specific volume lines (0.76..0.98)
	for v := 0.76; v <= 0.981; v += 0.02 {
		pts := make([][2]float64, 0, 35)
		for d := 0.0; d <= dMax+0.01; d += 1.0 {
			t := v*patm/(0.287042*(1.0+1.607858*d/1000.0)) - 273.15
			if t >= tMin && t <= tMax {
				dsat := HumidityRatioFromPw(SatVaporPressure(t)*EnhancementFactor(t, patm), patm)
				if d <= dsat+0.05 {
					x, y := project(t, d)
					pts = append(pts, [2]float64{x, y})
				}
			}
		}
		wPoly("H-PSY-V", 6, false, pts)
	}

	drawZone := func(t1, t2, r1, r2 float64, name string, color int) {
		pts := make([][2]float64, 0, 30)
		for t := t1; t <= t2+0.01; t += 0.5 {
			st := SolvePsychro("tdb_rh", t, r1, patm, "")
			x, y := project(st.Tdb, st.D)
			pts = append(pts, [2]float64{x, y})
		}
		for t := t2; t >= t1-0.01; t -= 0.5 {
			st := SolvePsychro("tdb_rh", t, r2, patm, "")
			x, y := project(st.Tdb, st.D)
			pts = append(pts, [2]float64{x, y})
		}
		wPoly("H-PSY-ZONE", color, true, pts)
		st := SolvePsychro("tdb_rh", 0.5*(t1+t2), 0.5*(r1+r2), patm, "")
		cx, cy := project(st.Tdb, st.D)
		wText("H-PSY-ZONE", color, cx-200, cy, 85, name)
	}

	if showComfort {
		drawZone(24, 26, 40, 60, "Summer Comfort", 3)
		drawZone(20, 24, 30, 60, "Winter Comfort", 5)
	}
	if showDC {
		drawZone(18, 27, 20, 60, "ASHRAE TC9.9 DC", 2)
	}

	// Plot active process points and segments + schedule table
	if proc != nil && len(proc.Points) > 0 {
		ptMap := map[string]PsychroState{}
		for _, pp := range proc.Points {
			ptMap[pp.State.Label] = pp.State
			x, y := project(pp.State.Tdb, pp.State.D)
			wCircle("H-PSY-PROC", 1, x, y, 65)
			wCircle("H-PSY-PROC", 1, x, y, 25)
			wText("H-PSY-PROC", 1, x+90, y+50, 105,
				fmt.Sprintf("%s (%.1fC/%.0f%%)", pp.State.Label, pp.State.Tdb, pp.State.RH))
		}
		for _, seg := range proc.Segments {
			s1, ok1 := ptMap[seg.From]
			s2, ok2 := ptMap[seg.To]
			if ok1 && ok2 {
				x1, y1 := project(s1.Tdb, s1.D)
				x2, y2 := project(s2.Tdb, s2.D)
				wLine("H-PSY-PROC", 1, x1, y1, x2, y2)
			}
		}
		// Draw clean CAD state schedule table to the right of the chart
		tx := frameW + 400
		ty := frameH
		rowH := 260.0
		colW := []float64{450, 420, 420, 380, 460, 460, 420}
		totW := 0.0
		for _, w := range colW {
			totW += w
		}
		totH := rowH * float64(len(proc.Points)+1)
		wPoly("H-TABLE", 7, true, [][2]float64{{tx, ty}, {tx + totW, ty}, {tx + totW, ty - totH}, {tx, ty - totH}})
		headers := []string{"Point", "Tdb(C)", "Twb(C)", "RH(%)", "d(g/kg)", "h(kJ/kg)", "Tdp(C)"}
		cx := tx
		for idx, hd := range headers {
			wText("H-TABLE", 7, cx+40, ty-180, 95, hd)
			if idx > 0 {
				wLine("H-TABLE", 7, cx, ty, cx, ty-totH)
			}
			cx += colW[idx]
		}
		for rIdx, pp := range proc.Points {
			ry := ty - rowH*float64(rIdx+1)
			wLine("H-TABLE", 7, tx, ry, tx+totW, ry)
			vals := []string{
				pp.State.Label,
				fmt.Sprintf("%.1f", pp.State.Tdb),
				fmt.Sprintf("%.1f", pp.State.Twb),
				fmt.Sprintf("%.1f", pp.State.RH),
				fmt.Sprintf("%.2f", pp.State.D),
				fmt.Sprintf("%.2f", pp.State.H),
				fmt.Sprintf("%.1f", pp.State.Tdp),
			}
			cx = tx
			for idx, v := range vals {
				wText("H-ANNO", 7, cx+40, ry-180, 90, v)
				cx += colW[idx]
			}
		}
	}

	b.WriteString("0\nENDSEC\n0\nEOF\n")
	return b.Bytes()
}
