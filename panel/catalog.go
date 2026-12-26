package main

import (
	"strings"
)

// CommandItem describes a single CAD command exposed in the dockable side panel.
type CommandItem struct {
	Code     string // Pure ASCII CAD command (e.g. "FD")
	Title    string // Short clean Chinese label shown on button
	Desc     string // Detailed tooltip/status bar explanation
	Keywords string // Extra search keywords (pinyin initials / aliases)
}

// CategoryGroup is a collapsible module section in the GeekLab side panel.
type CategoryGroup struct {
	ID       string
	Name     string
	Expanded bool
	Commands []CommandItem
}

// FavoriteCommands are the 12 highest-frequency GeekLab daily shortcuts pinned at the top.
var FavoriteCommands = []CommandItem{
	{Code: "DSDRAW", Title: "AI画图", Desc: "DeepSeek API 双向接管CAD读图与直接画图(单步UNDO)"},
	{Code: "DTDB", Title: "底图对比", Desc: "新旧建筑底图智能对比，绿标新增/红标删除/灰显无变"},
	{Code: "DTCL", Title: "底图灰显", Desc: "建筑底图图层/实体/非暖通块内一键深度置灰锁定"},
	{Code: "FJSB", Title: "房间识别", Desc: "框选平面图识别房间边界/名称/面积体积负荷表+Excel"},
	{Code: "BHCP", Title: "编号重排", Desc: "框选设备编号按从左到右、从上到下自动重新排序"},
	{Code: "BHJC", Title: "编号查重", Desc: "设备与图纸编号重复与遗漏自动检查并红圈标出"},
	{Code: "WZTZ", Title: "文字替换", Desc: "框选文字批量查找与替换字符串"},
	{Code: "BZDQ", Title: "文字对齐", Desc: "单行/多行标注文字一键整齐对齐 (完整保护MTEXT角度)"},
	{Code: "EXGX", Title: "Excel回写", Desc: "Excel数据差异预览并一键批量更新回写至CAD"},
	{Code: "STJC", Title: "智能审图", Desc: "一键检查重号/叠字/旧项目名/未闭合区/错字并定位"},
	{Code: "PLDY", Title: "批量PDF", Desc: "自动识别混合尺寸图框并按图号图名批量打印PDF"},
	{Code: "HXSTUDIO", Title: "联动图表", Desc: "打开与侧边面板视觉联动的焓湿图/压焓图工作站"},
}

// DefaultCatalog returns the GeekLab 暖通社 10-Module, 182-Command catalog.
func DefaultCatalog() []CategoryGroup {
	return []CategoryGroup{
		{
			ID: "arch", Name: "01 建筑底图处理", Expanded: true,
			Commands: []CommandItem{
				{Code: "DTDB", Title: "新旧建筑底图智能对比", Desc: "新旧版建筑底图几何签名对比，绿标新增/红标删除/灰显无变化并出表", Keywords: "ditu duibi biangeng diff 底图对比"},
				{Code: "DTCL", Title: "一键建筑底图灰显锁定", Desc: "建筑图层、强改色实体及非暖通图块内部统一8号灰并锁定", Keywords: "ditu huixian bianhui gray"},
				{Code: "DTQL", Title: "一键清理建筑底图", Desc: "删除无用建筑填充、标注与零长线并深度Purge，保护H-*暖通层", Keywords: "ditu qingli clean"},
				{Code: "DTWZS", Title: "批删无用文字/标注/家具", Desc: "按类型或关键词批量清理建筑标注、文字及家具图块", Keywords: "shanchu wenzi jiaju"},
				{Code: "ZWSB", Title: "自动识别建筑轴网", Desc: "识别水平/竖向轴网提取开间进深尺寸表并导出CSV", Keywords: "zhouwang grid axis"},
				{Code: "DTTH", Title: "一键替换建筑底图", Desc: "同基点同比例一键替换为新版建筑底图DWG/DXF", Keywords: "tihuan ditu replace"},
				{Code: "XRFX", Title: "外部参照路径批量修复", Desc: "检测全部丢失XREF路径并按新目录一键批量重定向", Keywords: "waibucanzhao xref path"},
				{Code: "Z0", Title: "全图/框选 Z 轴归零", Desc: "彻底解决图元不在同一平面导致的捕捉与修剪失效", Keywords: "guiling flatten z0"},
				{Code: "QLTU", Title: "深度清图瘦身", Desc: "多轮深度Purge冗余图块、图层与零长线段", Keywords: "qingtu purge"},
				{Code: "TCGB", Title: "批量关闭指定图层", Desc: "点选图元快速关闭所在图层", Keywords: "tuceng guanbi layer off"},
				{Code: "TCGD", Title: "孤立显示所选图层", Desc: "仅保留所选对象所在图层，隐藏其余图层", Keywords: "guli isolate"},
				{Code: "TCKQ", Title: "全开并解锁所有图层", Desc: "一键打开、解冻并解锁全图所有图层", Keywords: "quankai unlock"},
				{Code: "TCJD", Title: "点选快速冻结图层", Desc: "点选对象立即冻结所在图层", Keywords: "dongjie freeze"},
				{Code: "TCCZ", Title: "仅显示暖通专业图层", Desc: "一键隐藏非H-*建筑图层，专注核查暖通专业管线", Keywords: "nuantong tuceng"},
				{Code: "TCGL", Title: "极速图层专业视图切换", Desc: "纯entmod无弹窗瞬切全开/仅风/仅水/仅防排烟/仅设备", Keywords: "tuceng qiehuan view"},
				{Code: "FKSX", Title: "方框裁剪删除", Desc: "方框内外裁剪删除全部图元(预览确认)", Keywords: "fangkuang shanchu caijian jianren 框删"},
				{Code: "PLJD", Title: "多段线抽稀简化", Desc: "多段线冗余顶点抽稀清理防CAD卡顿", Keywords: "chouxi jianhua dingdian kadun 多段线"},
				{Code: "TCBF", Title: "图层状态快照", Desc: "保存/一键恢复全图图层开关冻结状态", Keywords: "tuceng kuaizhao baocun huifu 图层状态"},
				{Code: "TCYS", Title: "按色/类智能归层", Desc: "按实体颜色或图元类型自动拆分归层", Keywords: "yanse guiceng tuceng fenlei 归层"},
				{Code: "JHTJ", Title: "全图实体诊断表", Desc: "全图几何对象分类统计快速定位卡图元凶", Keywords: "shiti zhenduan tongji kadun 实体统计"},
			},
		},
		{
			ID: "draw", Name: "02 CAD高效绘图工具", Expanded: false,
			Commands: []CommandItem{
				{Code: "DXDQ", Title: "任意对象批量对齐", Desc: "支持图块/线/多段线/圆/文字左齐/右齐/顶齐/底齐/居中对齐", Keywords: "duiq对齐 align"},
				{Code: "DXDJ", Title: "任意对象批量等距排列", Desc: "按首尾均分或固定间距将对象水平/竖直等距排列", Keywords: "dengju pailie distribute"},
				{Code: "DXSX", Title: "批量修改颜色/图层/线型", Desc: "一键批量修改颜色、图层、线型或全部重置为随层ByLayer", Keywords: "shuxing yanse xianxing props"},
				{Code: "BLTZ", Title: "多对象原地批量缩放旋转", Desc: "多选图块或文字绕各自自身中心原地缩放或旋转(无捕捉偏移)", Keywords: "suofang xuanzhuan scale rotate"},
				{Code: "PLBH", Title: "多段线自动闭合", Desc: "将框选开放多段线一键设为严格闭合多段线", Keywords: "bihe close polyline"},
				{Code: "PLHB", Title: "断线/直线/圆弧自动连接", Desc: "按容差将断开的直线、圆弧、多段线连接为连续多段线", Keywords: "duanxian lianjie join merge"},
				{Code: "BJTQ", Title: "一键提取封闭区域边界", Desc: "点选房间或区域内部一键生成闭合多段线并回报面积", Keywords: "bianjie tiqu boundary"},
				{Code: "LJBB", Title: "按路径自动布置图块", Desc: "沿任意直线或多段线按固定间距或等分数量自动旋转布块", Keywords: "lujing bukai path array"},
				{Code: "QYBB", Title: "按区域均匀布置图块", Desc: "在指定矩形区域内按行列自动均匀阵列任意图块", Keywords: "quyu junbu array"},
				{Code: "QSEL", Title: "快速选择相同属性对象", Desc: "点选样板按同图层/类型/块名/颜色立即高亮选中全图同类", Keywords: "kuaisu xuanze qselect"},
				{Code: "DXGL", Title: "对象级一键隔离与恢复", Desc: "纯DXF组码60对象级隔离保留、隐藏与恢复，全版本通用", Keywords: "duixiang geli isolate"},
				{Code: "TXJX", Title: "单线转角零半径直角清理", Desc: "一键将相交管线修剪为利落直角转弯", Keywords: "zhijiao xiujian fillet"},
				{Code: "FD", Title: "绘制双线风管", Desc: "矩形/圆形双线风管，支持左/中/右贴墙对齐、Undo与自动弯头", Keywords: "fengguan duct"},
				{Code: "FDLJ", Title: "风管自动L/T连接", Desc: "两段风管一键生成标准L型弯头对接或T型三通分支", Keywords: "fengguan lianjie connect"},
				{Code: "FDS", Title: "单线转双线风管", Desc: "批量将单线中心线转为双线矩形/圆形风管并可选自动标注", Keywords: "danxian shuangxian"},
				{Code: "FDWT", Title: "标准风管弯头", Desc: "绘制低阻标准圆弧弯头及可选导流叶片", Keywords: "wantou elbow"},
				{Code: "FDST", Title: "风管三通/四通", Desc: "绘制规范T型三通或十字四通及导流喉口", Keywords: "santong sitong tee"},
				{Code: "FDBJ", Title: "变径/天圆地方", Desc: "绘制同心/左平/右平变径大小头及天圆地方", Keywords: "bianjing daxiaotou"},
				{Code: "FDBW", Title: "风管保温层", Desc: "直段与圆弧弯头一键添加或选管/全图删除保温层", Keywords: "baowen insulation"},
				{Code: "FDLG", Title: "绘制立风管", Desc: "绘制向上/向下矩形与圆形立风管断面符号", Keywords: "lifengguan riser"},
				{Code: "FDRG", Title: "波纹软风管", Desc: "绘制连接静压箱/盘管与风口的波纹软风管", Keywords: "ruanfengguan flex"},
				{Code: "FDFW", Title: "风管翻弯绕梁", Desc: "绘制风管局部上翻/下翻绕梁避让符号及标高差", Keywords: "fanwan raoliang"},
				{Code: "FDJY", Title: "消声静压箱", Desc: "一键绘制带吸声内衬的消声静压箱及规格标注", Keywords: "jingyaxiang plenum"},
				{Code: "FDFL", Title: "风管法兰分节线", Desc: "按标准板材模数自动生成风管法兰分节线", Keywords: "falan flange"},
				{Code: "FDED", Title: "风管编辑/重绘/刷", Desc: "修改规格/系统自动重绘双线管壁，或风管属性刷", Keywords: "bianji xiugai edit"},
				{Code: "FK", Title: "布置国标风口", Desc: "布置9种国标风口，支持旋转角与对齐墙线", Keywords: "fengkou diffuser"},
				{Code: "FKJB", Title: "房间风口矩阵均布", Desc: "点选对角点按行列数在房间内自动均布风口", Keywords: "junbu array"},
				{Code: "FVAL", Title: "插入风管阀门附件", Desc: "沿多段折线风管对齐连续插入防火阀/调节阀/消声器", Keywords: "fengfa damper"},
				{Code: "FKLG", Title: "风口自动连主风管", Desc: "自动搜索多段风管最近管段垂足生成连接支管", Keywords: "lianguan branch"},
				{Code: "FP", Title: "布置风机盘管(FCU)", Desc: "按冷量快速选型布置卧式暗装风机盘管", Keywords: "fengjipanguan fcu"},
				{Code: "FJ", Title: "插入暖通主机设备", Desc: "快速插入AHU/新风机/排烟风机/循环水泵符号", Keywords: "shebei ahu fan pump"},
				{Code: "SBJC", Title: "绘制设备混凝土基础", Desc: "一键生成带斜线剖面的设备基础及预留边", Keywords: "jichu base"},
				{Code: "PYAN", Title: "排烟阀手动执行机构", Desc: "绘制GB51251要求的距地1.4m排烟阀手动按钮", Keywords: "shoudong button"},
				{Code: "SG", Title: "绘制空调/采暖水管", Desc: "单管/双管/三管并行绘制冷冻/冷却/采暖/冷凝水管", Keywords: "shuiguan pipe"},
				{Code: "SGLJ", Title: "水管支干管自动连接", Desc: "支管按正交90度或45度斜三通接入干管并画焊点", Keywords: "shuiguan lianjie"},
				{Code: "SGLG", Title: "水管立管与递增编号", Desc: "布置空调/采暖立管符号并自动递增立管编号", Keywords: "liguan riser"},
				{Code: "SVAL", Title: "插入水管阀门附件", Desc: "沿多段折线水管对齐连续插入闸阀/蝶阀/Y滤/平衡阀", Keywords: "shuifa valve"},
				{Code: "SRQ", Title: "散热器选片与沿窗布", Desc: "按房间热负荷计算片数并沿外窗中心自动布置", Keywords: "sanreqi radiator"},
				{Code: "DNPG", Title: "回字形/蛇形地暖盘管", Desc: "100%正交零自交规范回字形地暖盘管及管长统计", Keywords: "dinuan floor heating"},
				{Code: "VRV", Title: "多联机与分歧管绘制", Desc: "VRV室内外机、冷媒管选径与Y型分歧管绘制", Keywords: "duolianji vrv vrf"},
				{Code: "SGZD", Title: "管线交叉遮挡打断", Desc: "完整支持LINE与LWPOLYLINE下层管让上层管断线或跨弧", Keywords: "jiaocha daduan cross"},
				{Code: "SGTG", Title: "穿墙套管与预留洞口", Desc: "绘制02S404防水套管与结构预留洞口并写入提资属性", Keywords: "taoguan dongkou sleeve"},
				{Code: "XTPY", Title: "防排烟系统图生成", Desc: "按楼层数一键生成排烟/加压立管系统图", Keywords: "xitongtu paiyan"},
				{Code: "XTLRY", Title: "冷热源机房原理图", Desc: "一键生成冷机/水泵/分集水器/冷却塔/定压原理图", Keywords: "jifang yuanlitu"},
				{Code: "XTCN", Title: "采暖/水立管系统图", Desc: "一键生成采暖/空调水竖向立管系统图", Keywords: "cainuan xitongtu"},
				{Code: "XTVRV", Title: "VRV多联机原理图", Desc: "一键生成多联机室外机-分歧管-室内机原理图", Keywords: "vrv xitongtu"},
				{Code: "FGBZ2", Title: "双线风管中线提取", Desc: "自动配对平行双线风管外壁提取精确中心线", Keywords: "zhongxinxian tiqu"},
				{Code: "XDDK", Title: "交点批量打断", Desc: "线条/管线在交点处一键批量打断", Keywords: "jiaodian daduan breakall 管线打断"},
				{Code: "DXPX", Title: "精准单项属性刷", Desc: "仅刷图层/仅刷颜色/仅刷字高/仅刷块比例", Keywords: "shuxing shua geshi matchprop 属性刷"},
				{Code: "PLFX", Title: "管线反转标流向", Desc: "多段线/管线中心线方向反转并画流向箭头", Keywords: "fanzhuan liuxiang jiantou 方向"},
				{Code: "WJJG", Title: "修订云线变更标", Desc: "一键绘制设计变更修订云线与版次三角标", Keywords: "xiuding yunxian biangeng sanjiao 变更"},
				{Code: "KJBL", Title: "比例换算字高适配", Desc: "全局切换图纸出图比例并同步缩放文字字高", Keywords: "bili zigaoshipei chutu 比例"},
				{Code: "FGLD", Title: "风/水管穿墙留洞", Desc: "风管/水管穿墙穿板留洞生成与提资表CSV", Keywords: "liudong kongdong chuanqiang tizi 留洞"},
				{Code: "FGPX", Title: "风管贴边偏心变径", Desc: "风管左侧/右侧/中心对齐偏心变径自动绘制", Keywords: "pianxin bianjing tiebian fengguan 偏心"},
				{Code: "FGBD", Title: "风管支吊架布置", Desc: "按GB50243规范间距沿风管自动布置支吊架", Keywords: "zhidiaojia fengguan zhijia 支架"},
				{Code: "SGBD", Title: "水管支吊架布置", Desc: "按管径规范间距沿水管自动布置支吊架", Keywords: "zhidiaojia shuiguan zhijia 水管支架"},
			},
		},
		{
			ID: "text", Name: "03 智能文字与标注", Expanded: false,
			Commands: []CommandItem{
				{Code: "WZTZ", Title: "文字批量查找替换", Desc: "框选文字批量查找替换字符串 (改系统号/管径/项目名)", Keywords: "tihuan chazhao replace"},
				{Code: "BZDQ", Title: "文字自动整齐对齐", Desc: "水平/竖向左齐/右齐/等间距对齐，完整保护MTEXT旋转角", Keywords: "duiq对齐 align text"},
				{Code: "WZBR", Title: "文字自动避让去重叠", Desc: "检测重叠TEXT/MTEXT包围盒并自动迭代推开避让", Keywords: "birang chongdie avoid"},
				{Code: "WZZG", Title: "文字批量修改高度", Desc: "一键统一所选文字高度与宽高比因子", Keywords: "zigao height"},
				{Code: "WZSH", Title: "文字样式字高格式刷", Desc: "点选样本文字一键统一样式、字高、图层与宽高比", Keywords: "geshishua brush"},
				{Code: "SBBH", Title: "自动连续递增编号", Desc: "自定义前缀+步长连续点选标注设备/风口/立管编号", Keywords: "bianhao dizeng number"},
				{Code: "BHCP", Title: "编号按空间顺序重排", Desc: "框选设备编号按从左到右、从上到下预览确认批量重新编号", Keywords: "chongpai paixu renumber"},
				{Code: "BHJC", Title: "编号重复与遗漏检查", Desc: "按前缀自动检查重复编号与断号遗漏并红圈标出", Keywords: "chongfu yilou dup gap"},
				{Code: "WZJS", Title: "数字自动求和与运算", Desc: "框选图面数字一键求和、求均值或批量加减乘除", Keywords: "qiuhe yunsuan sum math"},
				{Code: "WZFY", Title: "暖通中英文离线互译", Desc: "内置暖通工程专业词典，支持中译英/英译中/双语对照", Keywords: "fanyi yingwen translate"},
				{Code: "WZCT", Title: "设计说明错别字/规范检查", Desc: "自动排查暖通常见错别字与废止国标规范号并可一键修复", Keywords: "cuobiezi jiucuo typo"},
				{Code: "ZTTH", Title: "字体缺失修复去问号", Desc: "一键替换图纸缺失字体样式，彻底修复中文问号乱码", Keywords: "ziti wenhao font"},
				{Code: "FDBZ", Title: "风管智能引出标注", Desc: "读取风管XDATA属性自动生成规范折线引出标注", Keywords: "fengguan biaozhu"},
				{Code: "SGBZ", Title: "水管管径标高坡度标注", Desc: "读取水管属性生成管径/标高引注或坡度箭头", Keywords: "shuiguan biaozhu"},
				{Code: "GXBZ", Title: "梁底与管线净高验算标注", Desc: "输入层高/梁高/管高自动验算吊顶净高并绘制管综标注", Keywords: "jinggao liangdi clearance"},
				{Code: "FJBZ", Title: "房间面积与排风量标注", Desc: "按精确鞋带重心在房间内标注面积、换气次数与排风量", Keywords: "fangjian biaozhu"},
				{Code: "FKBZ", Title: "风口与设备规格引注", Desc: "读取风口/设备/阀门属性生成引出标注", Keywords: "fengkou biaozhu"},
				{Code: "BGBZ", Title: "标高符号与批量升降", Desc: "绘制国标标高符号，支持同时升降独立标高及H+3.20内嵌文字", Keywords: "biaogao shengjiang elev"},
				{Code: "FLJT", Title: "气流/水流方向箭头", Desc: "绘制实心气流或水流指示箭头", Keywords: "jiantou arrow"},
				{Code: "SJSM", Title: "国标暖通设计总说明", Desc: "一键生成规范暖通空调施工图设计说明文本块", Keywords: "shejishuoming notes"},
				{Code: "WZZJ", Title: "文字批加前后缀", Desc: "文字批量添加或剥离指定前缀与后缀", Keywords: "qianzhui houzhui wenzi tianjia 前后缀"},
				{Code: "WZHZ", Title: "文字合并与拆分", Desc: "多条单行文字阅读顺序合并或按分隔符拆分", Keywords: "hebing chaifen wenzi 合并文字"},
				{Code: "WZXG", Title: "文字加框/加圆圈", Desc: "为选中文字一键添加矩形框/圆圈/下划线", Keywords: "jiakuang yuanquan tcircle 文字框"},
				{Code: "WZDX", Title: "英文大小写批转", Desc: "批量转换文字英文字母为大写/小写/首字母大写", Keywords: "daxiaoxie upper lower title 大小写"},
				{Code: "WZJX", Title: "倒字旋转一键归正", Desc: "消除镜像倒字与斜字自动归正为国标可读角度", Keywords: "daozi guizheng torient 倒字"},
				{Code: "ZBXB", Title: "工程施工坐标标注", Desc: "按国标X=/Y=双行引线标注施工定位坐标点", Keywords: "zuobiao biaozhu dingwei 坐标标注"},
				{Code: "BZLJ", Title: "轴网连续尺寸标注", Desc: "多点自动生成水平/垂直连续分尺寸与总尺寸", Keywords: "lianxu chicun zhouwang ddz 连续标注"},
				{Code: "SGPJ", Title: "管道坡度标高反算", Desc: "标注冷凝水/采暖管坡度箭头并自动反算终点标高", Keywords: "podu biaogao lengningshui 坡度"},
				{Code: "FDBH", Title: "阀门自动编号出表", Desc: "防火阀/排烟防火阀按阅读顺序编号并出清册CSV", Keywords: "famen fanghuofa bianhao 阀门编号"},
			},
		},
		{
			ID: "blocks", Name: "04 智能图块与共享图库", Expanded: false,
			Commands: []CommandItem{
				{Code: "HVBLK", Title: "712份原厂与国标图库", Desc: "矢量预览/分类筛选/一键插入712份开利/东芝/Titus/大金原厂及冷机水泵冷却塔图块", Keywords: "tuku block library chiller pump tower carrier toshiba titus daikin"},
				{Code: "BKGL", Title: "个人/企业/社区共享图库", Desc: "接入并管理个人、企业、厂家与GeekLab社区共享DXF图库", Keywords: "gongxiang qiye changjia"},
				{Code: "BKSC", Title: "常用图块收藏夹", Desc: "收藏高频图块或外部DXF实现一键快速调取插入", Keywords: "shoucang favorite"},
				{Code: "BKSX", Title: "图块属性(ATTRIB)批改", Desc: "批量修改多个属性图块的型号/功率/厂家/日期等属性标签", Keywords: "shuxing attrib edit"},
				{Code: "KTH", Title: "图块批量替换", Desc: "支持选区/全图替换图块并保留原位、比例与角度", Keywords: "tihuan kuai replace"},
				{Code: "KBTJ", Title: "图块数量分类统计+CSV", Desc: "统计选区或全图INSERT图块数量生成表并导出CSV", Keywords: "tongji shuliang count"},
				{Code: "DYFCU", Title: "大样: 风机盘管安装", Desc: "绘制FCU吊装与供回凝水接管施工大样图", Keywords: "dayang fcu"},
				{Code: "DYFHV", Title: "大样: 防火阀独立支架", Desc: "绘制70/280度防火阀穿防火墙大样", Keywords: "dayang fanghuofa"},
				{Code: "DYPUMP", Title: "大样: 水泵减振配管", Desc: "绘制循环水泵减振基座与进出口配管大样", Keywords: "dayang shuibeng"},
				{Code: "DYFSQ", Title: "大样: 分集水器旁通", Desc: "绘制分集水器与压差旁通阀大样", Keywords: "dayang fenjishuiqi"},
				{Code: "DYLQT", Title: "大样: 冷却塔基础配管", Desc: "绘制冷却塔屋面基础与平衡管大样", Keywords: "dayang lengqueta"},
				{Code: "DYPYF", Title: "大样: 排烟风机软接", Desc: "绘制高温排烟风机耐火软接与防雨百叶大样", Keywords: "dayang paiyanfengji"},
				{Code: "DYDN", Title: "大样: 地暖地面构造", Desc: "绘制低温热水地暖绝热层与豆石混凝土剖面大样", Keywords: "dayang dinuan"},
				{Code: "DYSRQ", Title: "大样: 散热器温控阀", Desc: "绘制散热器安装与恒温阀TRV大样", Keywords: "dayang sanreqi"},
				{Code: "DYKZ", Title: "大样: 抗震支吊架45度撑", Desc: "绘制GB50981机电抗震支吊架大样", Keywords: "dayang kangzhen"},
				{Code: "DYTG", Title: "大样: 02S404防水套管", Desc: "绘制穿墙刚性/柔性防水套管大样", Keywords: "dayang taoguan"},
				{Code: "DYXSQ", Title: "大样: 消声器独立吊架", Desc: "绘制阻抗复合消声器独立承重吊架大样", Keywords: "dayang xiaoshengqi"},
				{Code: "DYVRV", Title: "大样: 多联机分歧管", Desc: "绘制多联机分歧管水平安装与存油弯大样", Keywords: "dayang vrv"},
				{Code: "DYPZX", Title: "大样: 膨胀罐定压补水", Desc: "绘制闭式膨胀罐定压补水配管大样", Keywords: "dayang pengzhangguan"},
				{Code: "DYCH", Title: "大样: 冷水机组配管", Desc: "绘制冷水机组配管与抽管检修空间大样", Keywords: "dayang lengshuijizu"},
				{Code: "DYAHU", Title: "大样: AHU负压深水封", Desc: "绘制组合式空调机组功能段与负压水封大样", Keywords: "dayang ahu"},
				{Code: "BKCJ", Title: "原地快速建块", Desc: "选中对象自动防重名原地快速生成图块", Keywords: "jiankuai block bb 快速建块"},
				{Code: "BKGM", Title: "图块原地重命名", Desc: "点选图块直接修改块定义名称无需开弹窗", Keywords: "chongmingming rename 块改名"},
				{Code: "BKJD", Title: "不移位改块基点", Desc: "调整图块插入基点同时反向补偿全图实例位置", Keywords: "jidian tukuaibase 改基点"},
				{Code: "BKTY", Title: "块内归0层随块", Desc: "将图块内部实体统一归入0层与ByBlock防灰显失效", Keywords: "guiling byblock tukuai 块归零"},
				{Code: "KTSY", Title: "自动生成零多余图例", Desc: "扫描当前图纸真实使用的H-*图层与图块生成图例表", Keywords: "tuli legend zidong 图例表"},
			},
		},
		{
			ID: "rooms", Name: "05 房间识别与面积统计", Expanded: true,
			Commands: []CommandItem{
				{Code: "FJSB", Title: "房间边界/名称识别与负荷表", Desc: "一键框选平面图识别房间名称/面积/体积/冷热负荷/新风并导出Excel", Keywords: "fangjian shibie mianji excel room"},
				{Code: "MJLE", Title: "闭合区域面积标注累加", Desc: "自动标注多段线/圆面积并按鞋带重心累计总面积", Keywords: "mianji leijia area"},
				{Code: "FHJS", Title: "房间冷热负荷与新风估算", Desc: "按GB50736估算单间冷热负荷、新风量及盘管选型", Keywords: "fuhe load"},
				{Code: "CLTJ", Title: "通用线长与闭合面积统计", Desc: "统计任意直线/多段线/圆/弧总长度及闭合面积", Keywords: "xianchang mianji"},
				{Code: "XJCC", Title: "分图层线长统计", Desc: "一键框选管线按图层汇总长度并插表/导出CSV", Keywords: "xianchang zcd changdu tongji 线长统计"},
			},
		},
		{
			ID: "excel", Name: "06 CAD与Excel双向联动", Expanded: true,
			Commands: []CommandItem{
				{Code: "BGDC", Title: "CAD表格导出Excel CSV", Desc: "自动聚类CAD文字行列结构导出Excel直接可读的UTF-8 BOM CSV", Keywords: "biaoge daochu excel export"},
				{Code: "BGDR", Title: "Excel/CSV表格导入CAD", Desc: "读取Excel另存的CSV自动适配列宽绘入标准CAD工程表", Keywords: "biaoge daoru excel import"},
				{Code: "WZDC", Title: "CAD文字带句柄导出Excel", Desc: "提取文字/图层/坐标/句柄至CSV，便于Excel批量修改回写", Keywords: "wenzi daochu handle"},
				{Code: "EXGX", Title: "Excel差异预览批量更新CAD", Desc: "按句柄或设备编号对比差异并经预览确认后批量更新CAD(支持UNDO)", Keywords: "excel gengxin huixie sync"},
				{Code: "EXDB", Title: "CAD与Excel数据差异检查", Desc: "只读比对Excel基准表与CAD图纸，红圈标出漏项与参数不符", Keywords: "excel duibi chayi diff"},
				{Code: "CLFG", Title: "风管材料与板厚表+CSV", Desc: "统计风管展开面积与GB50243镀锌钢板厚度并导出Excel", Keywords: "fengguan cailiao bom"},
				{Code: "CLSG", Title: "水管分系统长度表+CSV", Desc: "按系统与管径汇总空调/采暖水管长度并导出Excel", Keywords: "shuiguan cailiao bom"},
				{Code: "CLSB", Title: "设备风口阀门表+CSV", Desc: "自动汇总图面设备/风口/阀门清单并导出Excel", Keywords: "shebei cailiao bom"},
				{Code: "TZKD", Title: "暖通提资预留洞口表+CSV", Desc: "自动汇总穿墙套管与预留洞口提资表并导出Excel", Keywords: "tizi dongkou"},
				{Code: "GCTZ", Title: "暖通三专业提资表", Desc: "一键生成暖通向建筑/结构/电气专业提资汇总表+CSV", Keywords: "tizi jianzhu jiegou dianqi 三专业提资"},
			},
		},
		{
			ID: "calc", Name: "07 暖通专业计算工具", Expanded: false,
			Commands: []CommandItem{
				{Code: "HXSTUDIO", Title: "启动独立焓湿图/计算工作站", Desc: "打开原生桌面交互焓湿图、10种制冷剂压焓图与水力热工工作站", Keywords: "gongzuozhan studio hanshi"},
				{Code: "HXTU", Title: "绘制CAD全矢量焓湿图", Desc: "绘制国标135度斜角i-d与ASHRAE正交t-d全矢量焓湿图(0~5000m)", Keywords: "hanshitu psychro"},
				{Code: "HXPT", Title: "6模式14项湿空气求解", Desc: "Hyland-Wexler真实气体方程求解14项物性并落点建表", Keywords: "shiqikongqi state"},
				{Code: "HXMIX", Title: "空气绝热混合与结雾校核", Desc: "两股湿空气精确质量混合及冬季过饱和结雾警告", Keywords: "hunhe mix"},
				{Code: "HXYC", Title: "夏季一次回风全流程+CSV", Desc: "W-C-L-O-N冷量/显潜冷/SHR/析湿/再热计算并绘入焓湿图", Keywords: "yicihuifeng ahu"},
				{Code: "HXEC", Title: "夏季二次回风节能过程", Desc: "W-C1-L-C2-N零再热节能处理过程计算", Keywords: "ercihuifeng"},
				{Code: "HXFP", Title: "新风+风机盘管(DOAS+FCU)", Desc: "新风处理至室内等焓/等露点与干工况盘管负荷核算", Keywords: "xinfeng panguan"},
				{Code: "HXDONG", Title: "冬季加热与加湿计算", Desc: "冬季一次回风加热量及干蒸汽/湿膜加湿量计算", Keywords: "dongji jiashi"},
				{Code: "HXZL", Title: "转轮除湿低露点工艺", Desc: "洁净室/锂电/医药车间转轮除湿+前后表冷计算", Keywords: "zhuanlun chushi"},
				{Code: "HXHR", Title: "全热/显热回收与防霜", Desc: "ERV/HRV回收功率核算及严寒冬季排风防结霜校核", Keywords: "rehuishou erv"},
				{Code: "HXADP", Title: "表冷器ADP与旁通ABF", Desc: "求解机器露点ADP/旁通系数ABF及绘制微弯表冷轨迹", Keywords: "biaoleng adp"},
				{Code: "HXCITY", Title: "全国358城气象查询落点", Desc: "检索GB50736全部358城冬夏温湿度海拔并同步全局气压", Keywords: "chengshi qixiang city"},
				{Code: "HXJS", Title: "湿空气初终态快算", Desc: "双状态点冷热量与析湿量快速计算器", Keywords: "hanshi kuaisuan"},
				{Code: "FLJS", Title: "风管水力与GB50243选型", Desc: "Altshul比摩阻、动压、总阻力及镀锌板厚自动选型", Keywords: "fengguan shuili duct"},
				{Code: "FLPH", Title: "风管多支路平衡校核", Desc: "并联风管阻力不平衡率与调节阀压头计算", Keywords: "fengguan pingheng"},
				{Code: "SLJS", Title: "水管水力与经济管径", Desc: "按负荷或流量自动选DN、校核流速比摩阻与橡塑保温厚", Keywords: "shuiguan shuili pipe"},
				{Code: "SLPH", Title: "水系统平衡与平衡阀Kv", Desc: "并联水路<=15%不平衡率校核及平衡阀Kv值反算+CSV", Keywords: "shuili pingheng kv"},
				{Code: "DWJS", Title: "冷凝水管径自动选型", Desc: "按GB50736表8.5.12由冷量自动选定冷凝水DN", Keywords: "lengningshui condensate"},
				{Code: "SBJS", Title: "水泵/风机功率与膨胀罐", Desc: "循环水泵轴功率、风机全压功率与闭式膨胀水箱容积", Keywords: "shuibeng fengji"},
				{Code: "PYJS", Title: "机械排烟计算(GB51251)", Desc: "排烟量、补风量、最小清晰高度与单口Vmax(4.6.14条)+CSV", Keywords: "paiyan smoke"},
				{Code: "JYJS", Title: "加压送风计算(GB51251)", Desc: "楼梯间/前室加压送风公式与表3.4.2双校核及1.2倍核算", Keywords: "jiaya pressurization"},
				{Code: "ZRPY", Title: "自然排烟窗面积校核", Desc: "自然排烟有效开窗面积与储烟仓厚度校核", Keywords: "ziran paiyan"},
				{Code: "FYSC", Title: "排烟30m保护半径核查", Desc: "一键画圆核查30m水平疏散/排烟保护半径与强条自检", Keywords: "baohubanjing 30m"},
				{Code: "JJJS", Title: "洁净室风量与FFU计算", Desc: "GB50073 ISO5~8及医院手术室送风量与FFU台数计算", Keywords: "jiejingshi cleanroom"},
				{Code: "JJFFU", Title: "洁净室FFU模数阵列均布", Desc: "吊顶FFU/HEPA高效送风口自动均布与满布率统计", Keywords: "ffu hepa"},
				{Code: "JJYC", Title: "洁净室跨门压差梯度", Desc: "绘制跨门压差箭头并执行>=5Pa规范强条校核", Keywords: "yacha pressure"},
				{Code: "KZFG", Title: "风管抗震支吊架布点", Desc: "沿已有折线风管按GB50981 9m/18m自动布点抗震支架", Keywords: "kangzhen fengguan"},
				{Code: "KZSG", Title: "水管抗震支吊架布点", Desc: "沿已有折线水管按GB50981 12m/24m自动布点抗震支架", Keywords: "kangzhen shuiguan"},
				{Code: "KZJS", Title: "抗震水平力与支架BOM", Desc: "GB50981水平地震力计算与全图抗震支架统计+CSV", Keywords: "kangzhen bom"},
				{Code: "ZSJS", Title: "噪声衰减与消声器选型", Desc: "直管/弯头/房间噪声衰减预测、分贝叠加与消声器长度", Keywords: "zaosheng xiaosheng"},
				{Code: "ZSNR", Title: "ISO 8倍频程NR曲线校核", Desc: "支持自定义8倍频程实测值或4类设备预设精确校核NR值", Keywords: "nr noise"},
				{Code: "RGK", Title: "围护结构K值与结露验算", Desc: "GB50176多层复合墙体传热系数K值与内表面结露验算", Keywords: "regong kzhi"},
				{Code: "RGLD", Title: "防结露最小保温厚度", Desc: "冷冻水管/低温风管防结露最小绝热保温厚计算", Keywords: "jielu baowen"},
				{Code: "FSQ", Title: "分集水器筒径核算详图", Desc: "分集水器筒体直径与长度计算并绘制国标详图", Keywords: "fenjishuiqi manifold"},
				{Code: "LQT", Title: "冷却塔补水量计算", Desc: "循环流量、蒸发损失、飘水与排污总补水量计算", Keywords: "lengqueta tower"},
				{Code: "LMCZ", Title: "多联机冷媒浓度强条校核", Desc: "R410A/R32/R134a制冷剂泄漏安全浓度上限校核", Keywords: "lengmei r410a r32"},
				{Code: "BHRQ", Title: "板式换热器LMTD选型", Desc: "逆流对数平均温差、换热面积与一二次水量选型", Keywords: "banhuan lmtd"},
				{Code: "GWRP", Title: "管网热伸长与补偿器", Desc: "供热管网热膨胀量dL与波纹补偿器数量核算", Keywords: "buchangqi expansion"},
				{Code: "GLF", Title: "锅炉房耗气与烟囱核算", Desc: "燃气耗量、烟囱直径与软化水箱容积计算", Keywords: "guolufang boiler"},
				{Code: "LKFH", Title: "冷库容积冷负荷估算", Desc: "高/中/低温冷库负荷估算与机组选型", Keywords: "lengku coldroom"},
				{Code: "ZXD", Title: "弹簧减振器隔振率选型", Desc: "水泵/冷机/风机减振器荷载、静变形与隔振传递率", Keywords: "jianzhen vibration"},
				{Code: "JNJS", Title: "暖通节能与投资回收期", Desc: "计算能效提升后的年节电量、年省电费、减碳与静态回收期", Keywords: "jieneng huishouqi energy"},
				{Code: "DWHS", Title: "暖通工程全能单位换算", Desc: "压力kPa/bar/mH2O、流量m3h/CFM、冷量kW/RT/BTU、温度即时换算", Keywords: "danwei huansuan convert"},
				{Code: "FGYL", Title: "风管最不利环路书", Desc: "风管最不利环路沿程+局部阻力详细计算书+CSV", Keywords: "zuibuli huanlu fengguan zuli 计算书"},
				{Code: "SGYL", Title: "水管扬程最不利书", Desc: "空调水系统最不利环路阻力与水泵扬程计算书+CSV", Keywords: "yangcheng shuibeng zuibuli 水力计算书"},
				{Code: "FKXH", Title: "智能风口选型校核", Desc: "按风量层高智能选型散流器并校核颈部风速射程", Keywords: "fengkou sanliuqi xuanxing shecheng 风口选型"},
				{Code: "SFJS", Title: "车库机房通风计算", Desc: "地下车库/锅炉房/机房平时通风与事故排风计算", Keywords: "cheku jifang tongfeng shigupaifeng 事故排风"},
				{Code: "RSJS", Title: "散热器片数计算", Desc: "按供回水温差与传热指数修正计算散热器片数", Keywords: "sanreqi pianshu cainuan 散热器"},
				{Code: "JZZB", Title: "制冷机房指标汇总", Desc: "冷水机组台数/冷冻冷却水量/总用电与补水汇总", Keywords: "zhileng jifang zhibiao lengshui 机房汇总"},
				{Code: "GRHS", Title: "地源热泵钻孔初算", Desc: "垂直双U地埋管峰值负荷/钻孔数与占地面积初算", Keywords: "diyuan rebeng dimaiguan zuankong 地源热泵"},
				{Code: "XFLJ", Title: "新风热回收校核", Desc: "新风换气机正压风量比/热回收效率与机内阻力", Keywords: "xinfeng rehuishou zhengya 新风校核"},
			},
		},
		{
			ID: "audit", Name: "08 智能图纸校核", Expanded: true,
			Commands: []CommandItem{
				{Code: "STJC", Title: "智能综合审图自检", Desc: "一键排查重号、重叠字、旧项目名残留、未闭合区、错字与图层异常", Keywords: "shentu jiaohe audit check"},
				{Code: "STDW", Title: "审图问题清单一键定位", Desc: "打开审图问题列表，选中或双击任意问题立即ZOOM精准定位", Keywords: "dingwei zoom issue"},
				{Code: "SBHD", Title: "平面图与设备表一致性核对", Desc: "双向核对平面图与设备表/系统图设备编号与数量差异", Keywords: "yizhi shebeibiao hedui"},
				{Code: "CGJC", Title: "重管重线自动检测高亮", Desc: "检测重复LINE与LWPOLYLINE并红圈高亮标记", Keywords: "chongxian duplicate"},
				{Code: "GJJC", Title: "管井上下对齐与风速核查", Desc: "多楼层管井上下对齐核查与风管风速超限检查", Keywords: "guanjing shaft"},
				{Code: "SYBX", Title: "审图意见修订云线标记", Desc: "快速绘制审图回复修订云线框与三角形修改编号", Keywords: "yunxian xiuding cloud"},
				{Code: "FGPZ", Title: "管综平面碰撞扫描", Desc: "自动扫描风管与水管/桥架交叉碰撞点标圈出表", Keywords: "pengzhuang guanzong jiaocha clash 管综碰撞"},
				{Code: "PYFQ", Title: "防烟分区面积核查", Desc: "按GB51251空间净高校核闭合防烟分区面积与长边", Keywords: "fangyan fenqu mianji gb51251 防烟分区"},
			},
		},
		{
			ID: "plot", Name: "09 批量打印与出图", Expanded: true,
			Commands: []CommandItem{
				{Code: "TKSB", Title: "自动识别图框图号图名", Desc: "自动扫描模型空间图框、图幅(A0~A3)、比例、图号与图名", Keywords: "tukuang shibie frame"},
				{Code: "TQXG", Title: "批量修改全图图签信息", Desc: "一键统一所有图框设计日期为今天、替换项目名或改属性标签", Keywords: "tuqian riqi titleblock"},
				{Code: "TZML", Title: "自动生成国标图纸目录+CSV", Desc: "按识别图框自动生成序号/图号/图名/图幅/比例目录表与Excel", Keywords: "mulu toc index"},
				{Code: "PLDY", Title: "混合图框批量打印PDF", Desc: "自动识别A0~A3混合尺寸图框按[图号_图名.pdf]一键批量输出PDF", Keywords: "dayin pdf plot batch 批量pdf"},
				{Code: "TZCF", Title: "按图框批量拆分独立DWG", Desc: "按各图框边界自动拆分为独立单张DWG文件(原图完整保留)", Keywords: "chaitu chaifen split dwg"},
				{Code: "TKCR", Title: "插入国标A0/A1/A2/A3图框", Desc: "快速插入标准国标暖通图框与会签栏", Keywords: "charu tukuang border"},
			},
		},
		{
			ID: "ai_sys", Name: "10 DeepSeek AI与系统管理", Expanded: true,
			Commands: []CommandItem{
				{Code: "DSDRAW", Title: "DeepSeek接管命令行画图", Desc: "在CAD命令行直接输入自然语言，触发DeepSeek自动读图+直接绘图(单步UNDO)", Keywords: "deepseek ai draw huatu jiegou 接管画图"},
				{Code: "DSREAD", Title: "实时扫描图纸反馈DeepSeek", Desc: "提取当前图纸图层/文字/图块/闭合房间JSON上下文给DeepSeek分析", Keywords: "deepseek read scan dutu 读图"},
				{Code: "DSCFG", Title: "DeepSeek API 密钥与模型配置", Desc: "配置DeepSeek API密钥(/key)并切换deepseek-chat或deepseek-reasoner模型", Keywords: "deepseek config key api 密钥"},
				{Code: "HVAISCAN", Title: "输出当前图纸JSON上下文", Desc: "静默扫描模型空间并生成geeklab_cad_ctx.json供AI双向读取", Keywords: "scan json ctx ai"},
				{Code: "HVAIRUN", Title: "单步UNDO执行AI绘图脚本", Desc: "安全执行DeepSeek生成的AutoLISP绘图指令并回传图元句柄JSON", Keywords: "run exec undo ai"},
				{Code: "HVAI", Title: "GeekLab AI 自然语言助手", Desc: "输入中文自然语言指令，预览确认后调用专业命令执行(支持UNDO)", Keywords: "ai agent zhineng zhushou"},
				{Code: "HVPANEL", Title: "呼出/置前常驻侧边拖窗", Desc: "重新打开或置前GeekLab Apple HIG 风格常驻侧边拖窗面板", Keywords: "tuochuang panel apple hig"},
				{Code: "HVAUTO", Title: "开关打开CAD自启侧边拖窗", Desc: "设置启动CAD时是否自动弹出常驻侧边拖窗", Keywords: "ziqi auto"},
				{Code: "HV", Title: "CAD内嵌十大模块总览", Desc: "打开原生DCL分类命令总览面板", Keywords: "zonglan main"},
				{Code: "HVSET", Title: "全局比例与默认参数设置", Desc: "设置1:50~1:500出图比例、字高、默认风管水管参数", Keywords: "shezhi bili settings"},
				{Code: "HVLAY", Title: "初始化27个国标暖通图层", Desc: "按GB/T 50114-2010一键初始化全套暖通专业图层", Keywords: "tuceng init layers"},
				{Code: "HVMENU", Title: "加载顶部菜单与左侧工具栏", Desc: "打开顶部【GeekLab暖通社】经典菜单与左侧竖向工具栏", Keywords: "caidan menu"},
				{Code: "HVENC", Title: "UTF-8/GBK双编码切换", Desc: "诊断当前CAD编码环境并支持手动切换UTF-8或GBK", Keywords: "bianma encoding"},
				{Code: "HVRELOAD", Title: "热重载全部25个插件模块", Desc: "免重启CAD即时热重载所有核心LISP模块", Keywords: "chongzai reload"},
				{Code: "HVDIAG", Title: "运行环境与路径一键自检", Desc: "核查25模块、侧边拖窗、Claude Code底层桌面中心、DeepSeek专家库、358城库与712图块路径", Keywords: "zijian diag check claude mcp"},
				{Code: "HVHELP", Title: "打开离线使用说明书", Desc: "打开论文级PDF/离线网页说明书、实机CAD视频教程与227项命令检索", Keywords: "bangzhu shuoming help"},
			},
		},
	}
}

// FilterCatalog performs case-insensitive keyword/code/title/description search across all 182 commands.
func FilterCatalog(groups []CategoryGroup, query string) []CommandItem {
	q := strings.ToLower(strings.TrimSpace(query))
	if q == "" {
		return nil
	}
	tokens := strings.Fields(q)
	var out []CommandItem
	for _, g := range groups {
		for _, c := range g.Commands {
			hay := strings.ToLower(c.Code + " " + c.Title + " " + c.Desc + " " + c.Keywords + " " + g.Name)
			matched := true
			for _, tk := range tokens {
				if !strings.Contains(hay, tk) {
					matched = false
					break
				}
			}
			if matched {
				out = append(out, c)
			}
		}
	}
	return out
}
