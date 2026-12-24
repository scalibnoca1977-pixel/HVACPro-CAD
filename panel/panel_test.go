package main

import (
	"path/filepath"
	"testing"
)

func TestCatalogCompletenessAndUniqueness(t *testing.T) {
	groups := DefaultCatalog()
	if len(groups) != 14 {
		t.Fatalf("expected 14 categories, got %d", len(groups))
	}
	total := TotalCatalogCommands(groups)
	if total != 142 {
		t.Fatalf("expected 142 unique commands, got %d", total)
	}
	seen := make(map[string]bool)
	for _, g := range groups {
		if len(g.Commands) == 0 {
			t.Fatalf("category %s has no commands", g.Name)
		}
		for _, c := range g.Commands {
			if c.Code == "" || c.Title == "" || c.Desc == "" {
				t.Fatalf("incomplete command entry: %+v", c)
			}
			for _, r := range c.Code {
				if r > 127 {
					t.Fatalf("command code %q must be pure ASCII", c.Code)
				}
			}
			if seen[c.Code] {
				t.Fatalf("duplicate command code in catalog: %s", c.Code)
			}
			seen[c.Code] = true
		}
	}
	// Verify all favorites exist in catalog
	for _, fav := range FavoriteCommands {
		if !seen[fav.Code] {
			t.Fatalf("favorite command %s not found in main catalog", fav.Code)
		}
	}
}

func TestFilterCatalog(t *testing.T) {
	groups := DefaultCatalog()
	cases := []struct {
		query string
		want  string
	}{
		{"FD", "FD"},
		{"排烟", "PYJS"},
		{"焓湿", "HXTU"},
		{"抗震", "KZFG"},
		{"底图", "DTCL"},
		{"净高", "GXBZ"},
		{"拖窗", "HVPANEL"},
		{"fengguan", "FD"},
		{"vrv", "VRV"},
	}
	for _, tc := range cases {
		res := FilterCatalog(groups, tc.query)
		if len(res) == 0 {
			t.Fatalf("query %q returned 0 results", tc.query)
		}
		found := false
		for _, item := range res {
			if item.Code == tc.want {
				found = true
				break
			}
		}
		if !found {
			t.Fatalf("query %q did not match expected command %s", tc.query, tc.want)
		}
	}
}

func TestComputeDockedRect(t *testing.T) {
	work := Rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}
	cad := Rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}

	st := DefaultPanelState()
	st.DockMode = DockLeft
	r := ComputeDockedRect(cad, work, st, 1.0)
	if r.Left != 8 || r.Width() != 256 || r.Top != 138 || r.Bottom != 986 {
		t.Fatalf("unexpected left docked rect: %+v", r)
	}

	st.DockMode = DockRight
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Right != 1910 || r.Width() != 256 {
		t.Fatalf("unexpected right docked rect: %+v", r)
	}

	st.Collapsed = true
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Width() != 30 {
		t.Fatalf("expected collapsed width 30, got %d", r.Width())
	}

	st.Collapsed = false
	st.DockMode = DockFloat
	st.FloatX = 3000 // off-screen should clamp inside monitor
	st.FloatY = -50
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Right > work.Right || r.Top < work.Top {
		t.Fatalf("floating rect did not clamp inside work area: %+v", r)
	}
}

func TestPanelStatePersistence(t *testing.T) {
	dir := t.TempDir()
	p := filepath.Join(dir, "panel_state.json")
	st := DefaultPanelState()
	st.DockMode = DockRight
	st.Theme = ThemeLight
	st.Pinned = true
	st.Width = 280
	if err := SavePanelState(p, st); err != nil {
		t.Fatalf("SavePanelState failed: %v", err)
	}
	loaded := LoadPanelState(p)
	if loaded.DockMode != DockRight || loaded.Theme != ThemeLight || !loaded.Pinned || loaded.Width != 280 {
		t.Fatalf("state roundtrip mismatch: %+v", loaded)
	}
}
