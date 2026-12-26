package main

// Core data models for GeekLab 暖通社 v8.0
// Architecture: Claude Code Underlying Execution Runtime (CLI + MCP + Messages API)
//               + DeepSeek API HVAC Expert Knowledge Base (专家库角色，供 Claude Code 提问).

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

// ClaudeCodeConfig stores settings for the underlying Claude Code execution runtime.
type ClaudeCodeConfig struct {
	RuntimeMode         string `json:"runtime_mode"`          // auto | claude_cli | anthropic_api
	CLIBinary           string `json:"cli_binary"`            // optional custom path to claude / claude.exe
	AnthropicAPIKey     string `json:"anthropic_api_key"`     // ANTHROPIC_API_KEY / ANTHROPIC_AUTH_TOKEN
	AnthropicBaseURL    string `json:"anthropic_base_url"`    // default https://api.anthropic.com (supports relays)
	AnthropicModel      string `json:"anthropic_model"`       // default claude-sonnet-4-6
	PermissionMode      string `json:"permission_mode"`       // acceptEdits | plan | bypassPermissions
	AutoConsultDeepSeek bool   `json:"auto_consult_deepseek"` // instruct Claude Code to query DeepSeek Expert KB
	MaxTurns            int    `json:"max_turns"`
	UpdatedAt           string `json:"updated_at"`
}

type ClaudeCodeConfigView struct {
	RuntimeMode         string `json:"runtime_mode"`
	CLIDetected         bool   `json:"cli_detected"`
	CLIBinary           string `json:"cli_binary"`
	CLIVersion          string `json:"cli_version"`
	APIConfigured       bool   `json:"api_configured"`
	MaskedAPIKey        string `json:"masked_api_key"`
	AnthropicBaseURL    string `json:"anthropic_base_url"`
	AnthropicModel      string `json:"anthropic_model"`
	PermissionMode      string `json:"permission_mode"`
	AutoConsultDeepSeek bool   `json:"auto_consult_deepseek"`
	MaxTurns            int    `json:"max_turns"`
	ActiveEngine        string `json:"active_engine"` // claude_code_cli | claude_code_api | claude_code_local
	MCPConfigPath       string `json:"mcp_config_path"`
	WorkspaceDir        string `json:"workspace_dir"`
	SessionID           string `json:"session_id"`
	UpdatedAt           string `json:"updated_at"`
}

// DeepSeekConfig stores settings for the DeepSeek API HVAC Expert Knowledge Base role.
type DeepSeekConfig struct {
	APIKey         string `json:"api_key"`
	BaseURL        string `json:"base_url"`
	Model          string `json:"model"` // deepseek-reasoner (R1 专家深度推理) | deepseek-chat (V3 极速专家)
	MaxSteps       int    `json:"max_steps"`
	AutoSaveMemory bool   `json:"auto_save_memory"`
	UpdatedAt      string `json:"updated_at"`
}

type DeepSeekConfigView struct {
	Configured     bool   `json:"configured"`
	MaskedKey      string `json:"masked_key"`
	BaseURL        string `json:"base_url"`
	Model          string `json:"model"`
	Role           string `json:"role"`
	MaxSteps       int    `json:"max_steps"`
	AutoSaveMemory bool   `json:"auto_save_memory"`
	UpdatedAt      string `json:"updated_at"`
}

// ExpertConsultation records one question Claude Code asked the DeepSeek HVAC Expert KB.
type ExpertConsultation struct {
	ID             string   `json:"id"`
	Topic          string   `json:"topic"`
	Question       string   `json:"question"`
	DrawingContext string   `json:"drawing_context,omitempty"`
	CodeRefs       []string `json:"code_refs,omitempty"`
	Reasoning      string   `json:"reasoning,omitempty"` // DeepSeek-R1 reasoning_content chain
	Answer         string   `json:"answer"`
	Model          string   `json:"model"`
	Source         string   `json:"source"` // deepseek_api | local_gb_kb
	DurationMs     int64    `json:"duration_ms"`
	CreatedAt      string   `json:"created_at"`
}

type GBCodeEntry struct {
	Code     string   `json:"code"`
	Title    string   `json:"title"`
	Category string   `json:"category"`
	Summary  string   `json:"summary"`
	Keywords []string `json:"keywords"`
}

type ClaudeTodoItem struct {
	Content string `json:"content"`
	Status  string `json:"status"` // pending | in_progress | completed
}

type HermesMemoryItem struct {
	ID        string   `json:"id"`
	Kind      string   `json:"kind"` // drawing | calc | plugin | proposal | diagram | expert | preference | session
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
	Type  string  `json:"type"` // duct | pipe | room | diffuser | grille | grid | line | rect | circle | label | block
	X     float64 `json:"x"`
	Y     float64 `json:"y"`
	X2    float64 `json:"x2,omitempty"`
	Y2    float64 `json:"y2,omitempty"`
	W     float64 `json:"w,omitempty"`
	H     float64 `json:"h,omitempty"`
	R     float64 `json:"r,omitempty"`
	Rows  int     `json:"rows,omitempty"`
	Cols  int     `json:"cols,omitempty"`
	SX    float64 `json:"sx,omitempty"`
	SY    float64 `json:"sy,omitempty"`
	Text  string  `json:"text,omitempty"`
	Layer string  `json:"layer,omitempty"`
	Name  string  `json:"name,omitempty"`
	Scale float64 `json:"scale,omitempty"`
	Rot   float64 `json:"rot,omitempty"`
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
	CreatedBy   string     `json:"created_by"` // claude_code | hermes_ai | user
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
	Kind    string `json:"kind,omitempty"` // claude_plan | mcp_cad | deepseek_expert | workspace | memory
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
	OK               bool                 `json:"ok"`
	Mode             string               `json:"mode"`           // claude_code_cli | claude_code_api | claude_code_local
	RuntimeEngine    string               `json:"runtime_engine"` // human-readable runtime label
	Model            string               `json:"model"`
	SessionID        string               `json:"session_id,omitempty"`
	Reply            string               `json:"reply"`
	Todos            []ClaudeTodoItem     `json:"todos,omitempty"`
	ToolCalls        []ToolCallRecord     `json:"tool_calls"`
	ExpertConsults   []ExpertConsultation `json:"expert_consults,omitempty"`
	CreatedPlugins   []CustomTool         `json:"created_plugins,omitempty"`
	Artifacts        []GeneratedArtifact  `json:"artifacts,omitempty"`
	InlineSVG        string               `json:"inline_svg,omitempty"`
	SavedMemoryID    string               `json:"saved_memory_id,omitempty"`
	CADConnected     bool                 `json:"cad_connected"`
	CADEntitiesAdded int                  `json:"cad_entities_added"`
	Error            string               `json:"error,omitempty"`
}

type CADScanSummary struct {
	OK        bool                     `json:"ok"`
	DwgName   string                   `json:"dwg_name"`
	Scale     float64                  `json:"scale"`
	TotalEnts int                      `json:"total_entities"`
	Layers    []string                 `json:"layers"`
	Rooms     []map[string]interface{} `json:"rooms,omitempty"`
	Blocks    []map[string]interface{} `json:"blocks,omitempty"`
	Texts     []string                 `json:"texts,omitempty"`
	RawJSON   string                   `json:"raw_json,omitempty"`
	Source    string                   `json:"source"` // live_cad | fallback_snapshot
	Error     string                   `json:"error,omitempty"`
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
