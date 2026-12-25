package main

import "testing"

// TestAppleHIGPaletteWCAGContrast verifies EVERY text/background color pair in BOTH
// Apple HIG Light and Apple HIG Dark themes strictly meets >= 4.5:1 contrast per
// github.com/dickwu/apple-design-skill (references/tokens.md & references/web-build.md).
func TestAppleHIGPaletteWCAGContrast(t *testing.T) {
	for _, theme := range []string{ThemeLight, ThemeDark} {
		p := GetAppleHIGPalette(theme)
		pairs := []struct {
			name string
			fg   RGBColor
			bg   RGBColor
			minR float64
		}{
			{"Label on BgGrouped", p.Label, p.BgGrouped, 4.5},
			{"Label on CardBg", p.Label, p.CardBg, 4.5},
			{"Label on ControlBg", p.Label, p.ControlBg, 4.5},
			{"Label on ChromeBg", p.Label, p.ChromeBg, 4.5},
			{"Label on SegSelected", p.Label, p.SegSelected, 4.5},
			{"Label2 on BgGrouped", p.Label2, p.BgGrouped, 4.5},
			{"Label2 on CardBg", p.Label2, p.CardBg, 4.5},
			{"Label2 on ChromeBg", p.Label2, p.ChromeBg, 4.5},
			{"Label2 on SegTrack", p.Label2, p.SegTrack, 4.5},
			{"ProminentFg on AccentFill", p.ProminentFg, p.AccentFill, 4.5},
			{"AccentText on BgGrouped", p.AccentText, p.BgGrouped, 4.5},
			{"AccentText on CardBg", p.AccentText, p.CardBg, 4.5},
			{"AccentText on ControlBg", p.AccentText, p.ControlBg, 4.5},
			{"AccentText on TintedBg", p.AccentText, p.TintedBg, 4.5},
			{"GreenText on BgGrouped", p.GreenText, p.BgGrouped, 4.5},
			{"GreenText on CardBg", p.GreenText, p.CardBg, 4.5},
			{"RedText on BgGrouped", p.RedText, p.BgGrouped, 4.5},
			{"RedText on CardBg", p.RedText, p.CardBg, 4.5},
		}
		for _, tc := range pairs {
			ratio := ContrastRatio(tc.fg, tc.bg)
			if ratio < tc.minR {
				t.Errorf("[%s] %s contrast %.2f:1 < required %.1f:1 (fg=%+v bg=%+v)",
					theme, tc.name, ratio, tc.minR, tc.fg, tc.bg)
			}
		}
	}
}
