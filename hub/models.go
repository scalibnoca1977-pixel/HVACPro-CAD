package main

// Core data models for GeekLab 暖通社 v7.0 Hermes-Class HVAC AI Agent Desktop Platform.

type CADInstallation struct {
	ID              string `json:"id"`
	Vendor          string `json:"vendor"`
	Name            string `json:"name"`
	Version         string `json:"version"`
	ExePath         string `json:"exe_path"`
	Arch            string `json:"arch"`
	PluginInstalled bool   `json:"plugin_installed"`
	Running         bool   `json:"running"`
	WindowTitle     string `json:"window_title"`
	HWND            uint64 `json:"hwnd"`
}

type DeepSeekConfig struct {
	APIKey         string `json:"api_key"`
	BaseURL        string `json:"base_url"`
	Model          string `json:"model"`
	MaxSteps       int    `json:"max_steps"`
	AutoSaveMemory bool   `json:"auto_save_memory"`
	UpdatedAt      string `json:"updated_at"`
}

type DeepSeekConfigView struct {
	Configured     bool   `json:"configured"`
	MaskedKey      string `json:"masked_key"`
	BaseURL        string `json:"base_url"`
	Model          string `json:"model"`
	MaxSteps       int    `json:"max_steps"`
	AutoSaveMemory bool   `json:"auto_save_memory"`
	UpdatedAt      string `json:"updated_at"`
}

type HermesMemoryItem struct {
	ID        string   `json:"id"`
	Kind      string   `json:"kind"` // drawing | calc | plugin | proposal | diagram | preference | session
	Title     string   `json:"title"`
	Project   string   `json:"project"`
	Tags      []string `json:"tags"`
	Summary   string   `json:"summary"`
	Content   string   `json:"content"`
	Artifacts []string `json:"artifacts,omitempty"`
	CreatedAt string   `json:"created_at"`
}

type HermesSkill struct {
	ID            string   `json:"id"`
	Name          string   `json:"name"`
	Trigger       string   `json:"trigger"`
	Description   string   `json:"description"`
	Tags          []string `json:"tags"`
	StepsMarkdown string   `json:"steps_markdown"`
	Uses          int      `json:"uses"`
	UpdatedAt     string   `json:"updated_at"`
}

type ToolStep struct {
	Type   string  `json:"type"` // duct | pipe | room | diffuser | grille | grid | line | rect | circle | label | block
	X      float64 `json:"x"`
	Y      float64 `json:"y"`
	X2     float64 `json:"x2,omitempty"`
	Y2     float64 `json:"y2,omitempty"`
	W      float64 `json:"w,omitempty"`
	H      float64 `json:"h,omitempty"`
	R      float64 `json:"r,omitempty"`
	Rows   int     `json:"rows,omitempty"`
	Cols   int     `json:"cols,omitempty"`
	SX     float64 `json:"sx,omitempty"`
	SY     float64 `json:"sy,omitempty"`
	Text   string  `json:"text,omitempty"`
	Layer  string  `json:"layer,omitempty"`
	Name   string  `json:"name,omitempty"`
	Scale  float64 `json:"scale,omitempty"`
	Rot    float64 `json:"rot,omitempty"`
}

type CustomTool struct {
	ID          string     `json:"id"`
	Kind        string     `json:"kind"` // lisp | recipe | command
	Name        string     `json:"name"`
	CommandCode string     `json:"command_code"`
	Category    string     `json:"category"`
	Icon        string     `json:"icon"`
	Color       string     `json:"color"` // blue | green | orange | purple | teal | pink
	Description string     `json:"description"`
	LispCode    string     `json:"lisp_code,omitempty"`
	LispFile    string     `json:"lisp_file,omitempty"`
	RecipeSteps []ToolStep `json:"recipe_steps,omitempty"`
	CreatedBy   string     `json:"created_by"` // hermes_ai | user
	CreatedAt   string     `json:"created_at"`
}

type CatalogCommand struct {
	Code     string `json:"code"`
	ModuleID int    `json:"module_id"`
	Module   string `json:"module"`
	Name     string `json:"name"`
	Desc     string `json:"desc"`
	Icon     string `json:"icon"`
	Color    string `json:"color"`
	Featured bool   `json:"featured,omitempty"`
}

type BlockCatalogItem struct {
	ID       string `json:"id"`
	Category string `json:"category"`
	UIGroup  string `json:"ui_group"`
	Brand    string `json:"brand"`
	IsMfg    bool   `json:"is_mfg"`
	Name     string `json:"name"`
	RelPath  string `json:"rel_path"`
	Desc     string `json:"desc"`
	Entities int    `json:"entities"`
	SVG      string `json:"svg"`
}

type CalcSheetColumn struct {
	Key     string `json:"key"`
	Label   string `json:"label"`
	Unit    string `json:"unit,omitempty"`
	Numeric bool   `json:"numeric"`
	Sum     bool   `json:"sum,omitempty"`
}

type CalcSheet struct {
	ID      string                   `json:"id"`
	Title   string                   `json:"title"`
	Sub     string                   `json:"subtitle"`
	Columns []CalcSheetColumn        `json:"columns"`
	Rows    []map[string]interface{} `json:"rows"`
	Notes   string                   `json:"notes,omitempty"`
}

type ToolCallRecord struct {
	Tool    string `json:"tool"`
	Summary string `json:"summary"`
	OK      bool   `json:"ok"`
	Detail  string `json:"detail,omitempty"`
}

type GeneratedArtifact struct {
	Kind string `json:"kind"` // xlsx | proposal | plugin | svg | dxf
	Name string `json:"name"`
	Path string `json:"path"`
	URL  string `json:"url,omitempty"`
}

type AgentTurnResponse struct {
	OK               bool                `json:"ok"`
	Mode             string              `json:"mode"` // deepseek_hermes | offline_hermes
	Model            string              `json:"model"`
	Reply            string              `json:"reply"`
	ToolCalls        []ToolCallRecord    `json:"tool_calls"`
	CreatedPlugins   []CustomTool        `json:"created_plugins,omitempty"`
	Artifacts        []GeneratedArtifact `json:"artifacts,omitempty"`
	InlineSVG        string              `json:"inline_svg,omitempty"`
	SavedMemoryID    string              `json:"saved_memory_id,omitempty"`
	CADConnected     bool                `json:"cad_connected"`
	CADEntitiesAdded int                 `json:"cad_entities_added"`
	Error            string              `json:"error,omitempty"`
}

type CADScanSummary struct {
	OK          bool                     `json:"ok"`
	DwgName     string                   `json:"dwg_name"`
	Scale       float64                  `json:"scale"`
	TotalEnts   int                      `json:"total_entities"`
	Layers      []string                 `json:"layers"`
	Rooms       []map[string]interface{} `json:"rooms,omitempty"`
	Blocks      []map[string]interface{} `json:"blocks,omitempty"`
	Texts       []string                 `json:"texts,omitempty"`
	RawJSON     string                   `json:"raw_json,omitempty"`
	Source      string                   `json:"source"` // live_cad | fallback_snapshot
	Error       string                   `json:"error,omitempty"`
}

type CADExecResult struct {
	OK         bool     `json:"ok"`
	Created    int      `json:"created"`
	Handles    []string `json:"handles,omitempty"`
	Log        []string `json:"log,omitempty"`
	TargetCAD  string   `json:"target_cad,omitempty"`
	ScriptPath string   `json:"script_path,omitempty"`
	Message    string   `json:"message"`
}
