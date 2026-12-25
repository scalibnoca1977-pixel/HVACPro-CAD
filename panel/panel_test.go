package main

import (
	"path/filepath"
	"testing"
)

func TestCatalogCompletenessAndUniqueness(t *testing.T) {
	groups := DefaultCatalog()
	if len(groups) != 10 {
		t.Fatalf("expected 10 GeekLab modules, got %d", len(groups))
	}
	seen := make(map[string]string)
	total := 0
	for _, g := range groups {
		if len(g.Commands) == 0 {
			t.Fatalf("category %q has no commands", g.Name)
		}
		for _, c := range g.Commands {
			if c.Code == "" || c.Title == "" {
				t.Fatalf("empty code or title in %q: %+v", g.Name, c)
			}
			if prev, ok := seen[c.Code]; ok {
				t.Fatalf("duplicate command %q in %q and %q", c.Code, prev, g.Name)
			}
			seen[c.Code] = g.Name
			total++
		}
	}
	if total != 227 {
		t.Fatalf("expected 227 unique commands, got %d", total)
	}
	for _, fav := range FavoriteCommands {
		if _, ok := seen[fav.Code]; !ok {
			t.Fatalf("favorite command %q not found in DefaultCatalog", fav.Code)
		}
	}
}

func TestFilterCatalog(t *testing.T) {
	groups := DefaultCatalog()
	cases := []struct {
		query   string
		wantCmd string
	}{
		{"DSDRAW", "DSDRAW"},
		{"deepseek", "DSDRAW"},
		{"DTDB", "DTDB"},
		{"底图对比", "DTDB"},
		{"房间", "FJSB"},
		{"Excel", "EXGX"},
		{"批量PDF", "PLDY"},
		{"重排", "BHCP"},
		{"错别字", "WZCT"},
		{"节能", "JNJS"},
		{"换算", "DWHS"},
		{"AI", "HVAI"},
		{"焓湿", "HXTU"},
		{"线长", "XJCC"},
		{"留洞", "FGLD"},
		{"碰撞", "FGPZ"},
		{"扬程", "SGYL"},
		{"提资", "GCTZ"},
	}
	for _, tc := range cases {
		res := FilterCatalog(groups, tc.query)
		found := false
		for _, c := range res {
			if c.Code == tc.wantCmd {
				found = true
				break
			}
		}
		if !found {
			t.Errorf("FilterCatalog(%q) did not include expected command %q (got %d results)", tc.query, tc.wantCmd, len(res))
		}
	}
}

func TestAIAgentNaturalLanguageRouting(t *testing.T) {
	// Verify all 6 user-specified natural-language prompts + core & v5.0 HVAC prompts route cleanly offline
	cases := []struct {
		prompt  string
		wantCmd string
	}{
		{"帮我把当前图纸中所有设备按照从左到右、从上到下的顺序重新编号。", "BHCP"},
		{"帮我统计所有办公室的面积，生成Excel表格。", "FJSB"},
		{"对比这两版建筑图纸，标记所有发生变化的房间。", "DTDB"},
		{"检查设备表和平面图中的设备数量是否一致。", "SBHD"},
		{"把这个项目所有图框中的设计日期统一修改为今天。", "TQXG"},
		{"帮我将这20张图纸分别输出PDF，并按照图号和图名命名。", "PLDY"},
		{"把建筑底图一键灰显", "DTCL"},
		{"把Excel里的设备参数同步更新到CAD", "EXGX"},
		{"出图前全面审图校核一遍", "STJC"},
		{"检查一下设计说明有没有错别字和废止规范", "WZCT"},
		{"算一下冷机节能改造投资回收期", "JNJS"},
		{"冷吨和kW单位换算", "DWHS"},
		{"统计一下选中风管的总长度", "XJCC"},
		{"帮我算穿墙留洞尺寸并出提资表", "FGLD"},
		{"扫描风管和水管的管综碰撞点", "FGPZ"},
		{"生成水泵扬程计算书", "SGYL"},
	}
	for _, tc := range cases {
		plan := ParseNaturalIntent(tc.prompt)
		if plan == nil {
			t.Fatalf("ParseNaturalIntent(%q) returned nil, want %q", tc.prompt, tc.wantCmd)
		}
		if plan.Command != tc.wantCmd {
			t.Errorf("ParseNaturalIntent(%q) = %q, want %q", tc.prompt, plan.Command, tc.wantCmd)
		}
		if plan.Title == "" || plan.Risk == "" {
			t.Errorf("ParseNaturalIntent(%q) missing title/risk preview fields: %+v", tc.prompt, plan)
		}
	}
}

func TestComputeDockedRect(t *testing.T) {
	cad := Rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}
	work := Rect{Left: 0, Top: 0, Right: 1920, Bottom: 1040}

	st := DefaultPanelState()
	st.DockMode = DockLeft
	r := ComputeDockedRect(cad, work, st, 1.0)
	if r.Left != 8 || r.Width() != 380 || r.Top != 138 || r.Bottom != 986 {
		t.Fatalf("unexpected left-docked rect: %+v", r)
	}

	st.DockMode = DockRight
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Right != 1910 || r.Width() != 380 {
		t.Fatalf("unexpected right-docked rect: %+v", r)
	}

	st.Collapsed = true
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Width() != 30 {
		t.Fatalf("expected collapsed width 30, got %d", r.Width())
	}

	st.Collapsed = false
	st.DockMode = DockFloat
	st.FloatX = 5000
	st.FloatY = -200
	r = ComputeDockedRect(cad, work, st, 1.0)
	if r.Right > work.Right || r.Top < work.Top {
		t.Fatalf("floating rect was not clamped to work area: %+v", r)
	}
}

func TestPanelStatePersistence(t *testing.T) {
	tmp := filepath.Join(t.TempDir(), "panel_state.json")
	orig := DefaultPanelState()
	orig.DockMode = DockRight
	orig.Theme = ThemeLight
	orig.SendMode = SendKeystrokes
	orig.Pinned = true
	orig.Width = 280
	if err := SavePanelState(tmp, orig); err != nil {
		t.Fatalf("SavePanelState failed: %v", err)
	}
	loaded := LoadPanelState(tmp)
	if loaded != orig {
		t.Fatalf("state mismatch: got %+v, want %+v", loaded, orig)
	}
}
