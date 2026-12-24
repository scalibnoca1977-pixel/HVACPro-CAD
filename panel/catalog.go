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

// CategoryGroup is a collapsible section in the side panel.
type CategoryGroup struct {
	ID       string
	Name     string
	Expanded bool
	Commands []CommandItem
}

// FavoriteCommands are the 12 highest-frequency daily institute shortcuts shown at the top.
var FavoriteCommands = []CommandItem{
	{Code: "FD", Title: "绘风管", Desc: "绘制双线矩形/圆形风管 (支持居中/左齐/右齐与自动弯头)"},
	{Code: "SG", Title: "绘水管", Desc: "绘制空调冷冻/冷却/采暖单双三管并行水管"},
	{Code: "FK", Title: "布风口", Desc: "布置9种国标风口 (支持旋转对齐与风量标注)"},
	{Code: "FVAL", Title: "插风阀", Desc: "在风管上自动对齐插入防火阀/调节阀/消声器/软接"},
	{Code: "SVAL", Title: "插水阀", Desc: "在水管上自动对齐插入闸阀/蝶阀/Y滤/电动二通阀"},
	{Code: "SGZD", Title: "管交叉断", Desc: "直线/多段线管线交叉一键遮挡打断或跨接半圆弧"},
	{Code: "FDBZ", Title: "风管标注", Desc: "风管规格/系统/标高/风量智能引出标注"},
	{Code: "SGBZ", Title: "水管标注", Desc: "水管管径/标高引注与管道坡度箭头标注"},
	{Code: "DTCL", Title: "底图变灰", Desc: "建筑底图图层/实体/块内图元一键深度变灰锁定"},
	{Code: "Z0", Title: "Z轴归零", Desc: "全图或框选图元Z轴坐标一键归零"},
	{Code: "HXTU", Title: "矢量焓湿", Desc: "在CAD直接绘制全矢量国标135度/ASHRAE焓湿图"},
	{Code: "HVBLK", Title: "图块详图", Desc: "浏览插入463份国标DXF图块、大样详图与焓湿图"},
}

// DefaultCatalog returns the full 14-category, 142-command engineering catalog.
func DefaultCatalog() []CategoryGroup {
	return []CategoryGroup{
		{
			ID: "duct", Name: "1. 风管系统", Expanded: true,
			Commands: []CommandItem{
				{Code: "FD", Title: "绘制双线风管", Desc: "矩形/圆形双线风管绘制，支持居中/左齐/右齐、自动弯头与标高", Keywords: "fengguan fg duct"},
				{Code: "FDS", Title: "单线转双线风管", Desc: "将单线中心线批量转换为规范双线矩形/圆形风管", Keywords: "danxian shuangxian"},
				{Code: "FDLJ", Title: "风管自动连接", Desc: "两段风管一键L型弯头对接或T型三通自动分支连接", Keywords: "lianjie santong wantou connect"},
				{Code: "FDWT", Title: "标准风管弯头", Desc: "绘制低阻标准圆弧弯头及可选导流叶片", Keywords: "wantou elbow"},
				{Code: "FDST", Title: "风管三通/四通", Desc: "绘制规范T型三通或十字四通及导流喉口", Keywords: "santong sitong tee cross"},
				{Code: "FDBJ", Title: "变径/天圆地方", Desc: "绘制同心/左平/右平变径大小头及天圆地方", Keywords: "bianjing daxiaotou reducer"},
				{Code: "FDBW", Title: "风管保温层", Desc: "沿直管与弯头圆弧一键添加或局部/全部删除保温层", Keywords: "baowen insulation"},
				{Code: "FDLG", Title: "绘制立风管", Desc: "按GB/T 50114绘制向上/向下矩形与圆形立风管", Keywords: "lifengguan riser"},
				{Code: "FDRG", Title: "波纹软风管", Desc: "绘制连接静压箱/盘管与风口的波纹软风管", Keywords: "ruanfengguan flex"},
				{Code: "FDFW", Title: "风管翻弯绕梁", Desc: "绘制风管局部上翻/下翻绕梁避让符号及标高差", Keywords: "fanwan raoliang offset"},
				{Code: "FDJY", Title: "消声静压箱", Desc: "一键绘制带内衬吸声层的消声静压箱及规格标注", Keywords: "jingyaxiang plenum"},
				{Code: "FDFL", Title: "法兰分节线", Desc: "按1200/1500mm镀锌板标准模数生成风管法兰分节线", Keywords: "falan flange"},
				{Code: "FDED", Title: "风管编辑/风管刷", Desc: "修改风管尺寸/系统并同步重绘外壁，或属性刷给其他风管", Keywords: "bianji shua edit brush"},
			},
		},
		{
			ID: "term", Name: "2. 风口阀门与设备", Expanded: false,
			Commands: []CommandItem{
				{Code: "FK", Title: "布置国标风口", Desc: "9种国标风口连续布置，支持旋转角度与自动对齐墙线", Keywords: "fengkou diffuser grille"},
				{Code: "FKJB", Title: "房间风口均布", Desc: "框选房间按1/2边距自动矩形均布风口并均分风量", Keywords: "junbu array"},
				{Code: "FVAL", Title: "插入风管阀件", Desc: "点击风管任意折线段自动对齐插入70/280防火阀、调节阀、消声器", Keywords: "fanghuofa fengfa valve"},
				{Code: "FP", Title: "风机盘管布置", Desc: "按冷负荷自动选型FCU并连带接管点与送风口布置", Keywords: "fcu fengjipanguan"},
				{Code: "FJ", Title: "主要设备图库", Desc: "一键插入AHU/PAU/离心风机/轴流风机/水泵/冷机/冷却塔", Keywords: "shebei ahu pump chiller"},
				{Code: "SBJC", Title: "设备混凝土基础", Desc: "绘制块状或双条形设备混凝土基础并自动标注尺寸", Keywords: "jichu foundation"},
				{Code: "PYAN", Title: "排烟手动开启按钮", Desc: "绘制排烟阀/送风口墙面距地1.4m手动执行机构与连线", Keywords: "shoudong anniu smoke"},
				{Code: "FKLG", Title: "风口连主风管", Desc: "支持多段弯折主风管，风口一键垂直连支管并承继属性", Keywords: "lianzhi branch connect"},
			},
		},
		{
			ID: "pipe", Name: "3. 水管采暖与多联机", Expanded: false,
			Commands: []CommandItem{
				{Code: "SG", Title: "绘制单/双/三管", Desc: "绘制空调冷冻/冷却/采暖供回双管、三管及冷凝水管", Keywords: "shuiguan pipe"},
				{Code: "SGLJ", Title: "水管自动连接", Desc: "支管与主水管/设备一键正交L型或45度斜接自动连接", Keywords: "shuiguan lianjie connect"},
				{Code: "SGLG", Title: "水管立管与编号", Desc: "布置单立管或供回双立管并自动递增引出编号", Keywords: "liguan riser"},
				{Code: "SVAL", Title: "插入水管阀门", Desc: "点击水管任意折线段自动对齐插入闸阀/蝶阀/Y滤/电动二通阀", Keywords: "shuifa valve"},
				{Code: "SRQ", Title: "散热器选型布置", Desc: "按热负荷自动算片数(偶数片)并沿窗台居中布置", Keywords: "sanreqi radiator"},
				{Code: "DNPG", Title: "地暖盘管绘制", Desc: "单笔无自交规范回字形/蛇形地暖盘管，超120m自动预警", Keywords: "dinuan panguan floor heating"},
				{Code: "VRV", Title: "多联机与分歧管", Desc: "冷媒管自动选铜管径、Y型分歧管及VRV室内机布置", Keywords: "duolianji vrf lengmei"},
				{Code: "SGZD", Title: "管线交叉打断/跨弧", Desc: "同时支持直线与多段线，交叉处精准打断或绘制半圆跨接弧", Keywords: "jiaocha daduan zhedang break"},
				{Code: "SGTG", Title: "穿墙套管/预留洞", Desc: "绘制风管留洞、刚/柔性防水套管并写入XDATA供提资统计", Keywords: "taoguan yuliudong sleeve"},
			},
		},
		{
			ID: "calc", Name: "4. 暖通专业计算", Expanded: false,
			Commands: []CommandItem{
				{Code: "FLJS", Title: "风管水力计算", Desc: "按GB 50243自动选矩形/圆风管截面、风速、比摩阻与钢板厚", Keywords: "fengguan shuili duct calc"},
				{Code: "SLJS", Title: "水管水力计算", Desc: "按负荷或流量独立选管径、校核流速/比摩阻/保温厚并出表", Keywords: "shuiguan shuili pipe calc"},
				{Code: "FHJS", Title: "房间冷热负荷估算", Desc: "可点选闭合房间自动提面积，按GB 50736估算冷热负荷与新风", Keywords: "fuhe load"},
				{Code: "HXJS", Title: "湿空气状态计算器", Desc: "对话框输入初终态干球/湿度，算冷热量/析湿量并出CAD表", Keywords: "hanshi psychro"},
				{Code: "SBJS", Title: "水泵/风机/膨胀罐", Desc: "计算循环水泵功率、风机轴功率及闭式膨胀罐容积", Keywords: "shuibeng fengji pengzhang"},
			},
		},
		{
			ID: "smoke", Name: "5. 防排烟专项(GB51251)", Expanded: false,
			Commands: []CommandItem{
				{Code: "PYJS", Title: "机械排烟/Vmax计算", Desc: "按GB 51251算清晰高度、储烟仓、排烟量、补风量与Vmax+CSV", Keywords: "paiyan smoke vmax"},
				{Code: "JYJS", Title: "机械加压送风计算", Desc: "计算门洞风量L1+漏风L2/L3并与表3.4.2查表取大值+CSV", Keywords: "jiaya songfeng press"},
				{Code: "ZRPY", Title: "自然排烟开窗校核", Desc: "按开启角度折算有效排烟窗面积与储烟仓校核并出表", Keywords: "ziranpaiyan window"},
				{Code: "FYSC", Title: "30m核查与强条自检", Desc: "绘30m排烟保护半径圆、测两点排烟距、生成20K607强条表", Keywords: "30m banjing qiangtiao audit"},
			},
		},
		{
			ID: "anno", Name: "6. 专业标注与编号", Expanded: false,
			Commands: []CommandItem{
				{Code: "FDBZ", Title: "风管智能引出标注", Desc: "点选风管自动读取系统/规格/标高/风量生成规范折线引注", Keywords: "fengguan biaozhu"},
				{Code: "SGBZ", Title: "水管管径与坡度标注", Desc: "自动识别水管DN与标高引注，或绘制管道坡度箭头标注", Keywords: "shuiguan podu biaozhu"},
				{Code: "GXBZ", Title: "管综净高梁底校核", Desc: "输入层高/梁高/管高一键计算管底净高并标红预警净高不足", Keywords: "guanzong jinggao liangdi clearance"},
				{Code: "FJBZ", Title: "房间面积通风标注", Desc: "框选闭合房间批量计算面积、换气次数、排风量与补风量", Keywords: "fangjian mianji tongfeng"},
				{Code: "FKBZ", Title: "风口设备规格引注", Desc: "点选风口/风阀/设备自动识别XDATA参数引出标注", Keywords: "fengkou shebei biaozhu"},
				{Code: "BGBZ", Title: "标高符号与批量升降", Desc: "绘制国标标高符号，或批量升降独立标高及风管标注内H+标高", Keywords: "biaogao elevation shift"},
				{Code: "FLJT", Title: "气流/水流方向箭头", Desc: "快速绘制符合国标比例的实心气流/水流方向箭头", Keywords: "jiantou liuxiang arrow"},
				{Code: "SBBH", Title: "设备递增编号标注", Desc: "连续点选生成FCU-01/AHU-01等自动递增设备编号", Keywords: "bianhao tag"},
				{Code: "BZDQ", Title: "标注文字对齐整理", Desc: "TEXT/MTEXT一键竖向X对齐、水平Y对齐或等间距排布", Keywords: "duiqi align text"},
			},
		},
		{
			ID: "schem", Name: "7. 系统图与原理图", Expanded: false,
			Commands: []CommandItem{
				{Code: "XTPY", Title: "防排烟立管系统图", Desc: "一键生成多层排烟/加压送风/补风竖向系统原理图", Keywords: "xitongtu paiyan schematic"},
				{Code: "XTLRY", Title: "冷热源机房原理图", Desc: "一键生成1~4台冷机/水泵/冷却塔/分集水器/定压补水原理图", Keywords: "lengreyuan jifang chiller"},
				{Code: "XTCN", Title: "水系统立管展开图", Desc: "一键生成多层多立管空调水/采暖水双管立管展开系统图", Keywords: "cainuan kongtiaoshui liguan"},
				{Code: "XTVRV", Title: "多联机系统原理图", Desc: "一键生成VRV室外机/分支立管/室内机并自动标注各段铜管径", Keywords: "vrv duolianji xitongtu"},
			},
		},
		{
			ID: "takeoff", Name: "8. 材料统计与设计说明", Expanded: false,
			Commands: []CommandItem{
				{Code: "CLFG", Title: "风管面积与板厚统计", Desc: "按系统/规格汇总风管长度、镀锌板厚/面积与保温面积+CSV", Keywords: "tongji fengguan bom"},
				{Code: "CLSG", Title: "水管管径长度统计", Desc: "按系统与公称管径汇总水管长度与保温厚度+CSV", Keywords: "tongji shuiguan bom"},
				{Code: "CLSB", Title: "设备风口阀门材料表", Desc: "全图/框选自动统计设备、风口、风阀、水阀数量+CSV", Keywords: "shebei cailiaobiao bom"},
				{Code: "CLTJ", Title: "通用线长与面积统计", Desc: "按图层统计任意直线/多段线/圆弧总长度与闭合区域总面积", Keywords: "changdu mianji tlen"},
				{Code: "SJSM", Title: "国标暖通设计说明", Desc: "一键插入含GB50736/GB51251/GB55015标准条款的设计总说明", Keywords: "shejishuoming spec"},
			},
		},
		{
			ID: "audit", Name: "9. 管井校核与底图工具", Expanded: false,
			Commands: []CommandItem{
				{Code: "GJJC", Title: "管井对齐与风速校核", Desc: "多楼层轴网对齐偏差检验与风井净断面风速校核表", Keywords: "guanjing fengjing shaft"},
				{Code: "CGJC", Title: "重管重线检测清理", Desc: "检测重复LINE与重复LWPOLYLINE管线并高亮标记或一键清理", Keywords: "chongguan chongxian duplicate"},
				{Code: "TZKD", Title: "预留洞口提资汇总表", Desc: "汇总全部SGTG预留洞口与套管生成结构提资CAD表+CSV", Keywords: "tizi kaidong hole"},
				{Code: "DTCL", Title: "建筑底图深度变灰", Desc: "底图图层/非ByLayer实体/图块内部图元一键彻底变灰并锁定", Keywords: "ditu bianhui gray lock"},
				{Code: "Z0", Title: "全图/框选Z轴归零", Desc: "将图元Z坐标与多段线标高全部归零，根治捕捉错位与打不断", Keywords: "z0 guiling flatten"},
				{Code: "ZTTH", Title: "字体替换修问号乱码", Desc: "全图文字样式统一替换为国标SHX(gbenor+gbcbig)或仿宋TTF", Keywords: "ziti luanma font"},
				{Code: "QLTU", Title: "深度清图垃圾清理", Desc: "清理零长线、空文字并执行全量PURGE瘦身图纸", Keywords: "qingtu purge clean"},
				{Code: "TCGB", Title: "点选关闭图层", Desc: "连续点选对象即时关闭其所在图层", Keywords: "tuceng guanbi layoff"},
				{Code: "TCGD", Title: "框选孤立图层", Desc: "仅保留选中对象的图层显示，隐藏其他图层", Keywords: "tuceng guli layiso"},
				{Code: "TCKQ", Title: "全开并解锁图层", Desc: "一键打开、解冻并解锁当前图纸全部图层", Keywords: "tuceng quankai layon"},
				{Code: "TCJD", Title: "点选冻结图层", Desc: "连续点选对象冻结其所在图层", Keywords: "tuceng dongjie layfrz"},
				{Code: "TCCZ", Title: "仅显示暖通图层", Desc: "一键隐藏建筑结构底图，仅显示所有H-*暖通专业图层", Keywords: "nuantong tuceng"},
				{Code: "WZJS", Title: "图面数字批量运算", Desc: "框选数字文字一键求和、批量加减偏移或批量乘系数", Keywords: "wenzi qiuhe jisuan sum"},
				{Code: "TKCR", Title: "国标图框与图纸目录", Desc: "按当前出图比例插入A0/A1/A1加长/A2/A3图框或生成目录表", Keywords: "tukuang mulu titleblock"},
			},
		},
		{
			ID: "psychro", Name: "10. 焓湿图与空气处理", Expanded: false,
			Commands: []CommandItem{
				{Code: "HXSTUDIO", Title: "启动焓湿图工作站", Desc: "启动独立桌面版焓湿图/压焓图/358城气象与水力计算工作站", Keywords: "studio gongzuozhan"},
				{Code: "HXTU", Title: "CAD绘矢量焓湿图", Desc: "在CAD直接绘制全矢量国标135度斜角(i-d)或ASHRAE(t-d)焓湿图", Keywords: "hanshitu id chart"},
				{Code: "HXPT", Title: "6模式14项参数求解", Desc: "干湿球/露点/湿度/含湿量/比焓任意组合求解14项湿空气参数", Keywords: "zhuangtaidian state"},
				{Code: "HXMIX", Title: "绝热混合与结雾校核", Desc: "计算两股空气混合状态点与冬季低温结雾判定并在图上落点", Keywords: "hunhe jiewu mix"},
				{Code: "HXYC", Title: "夏季一次回风过程", Desc: "W-C-L-O-N一次回风全流程冷量/再热量计算与焓湿图绘线", Keywords: "yicihuifeng summer"},
				{Code: "HXEC", Title: "夏季二次回风节能", Desc: "零再热二次回风节能过程自动求解二次回风比与表冷负荷", Keywords: "ercihuifeng"},
				{Code: "HXFP", Title: "新风+风机盘管过程", Desc: "DOAS独立新风(等焓/干工况)+FCU负荷分离计算与绘图", Keywords: "xinfeng panguan doas"},
				{Code: "HXDONG", Title: "冬季加热与加湿", Desc: "冬季混合+加热+干蒸汽等温/湿膜等焓加湿全过程计算", Keywords: "dongji jiare jiashi winter"},
				{Code: "HXZL", Title: "转轮除湿低露点工艺", Desc: "前表冷+转轮除湿+后表冷低露点工业/洁净车间工艺计算", Keywords: "zhuanlun chushi desiccant"},
				{Code: "HXHR", Title: "全热/显热回收与防霜", Desc: "ERV/HRV热回收节能效益与冬季排风侧结霜风险校核", Keywords: "rehuishou erv hrv"},
				{Code: "HXADP", Title: "机器露点ADP与旁通", Desc: "计算表冷器机器露点ADP、旁通系数ABF并绘制真实表冷曲线", Keywords: "adp abf biaoleng"},
				{Code: "HXCITY", Title: "中国358城气象查询", Desc: "实时检索GB 50736全部358城冬夏室外气象参数并自动设海拔气压", Keywords: "chengshi qixiang city weather"},
			},
		},
		{
			ID: "clean", Name: "11. 洁净抗震声学热工", Expanded: false,
			Commands: []CommandItem{
				{Code: "JJJS", Title: "洁净室风量与FFU", Desc: "按GB 50073计算ISO5~8/手术室/负压病房风量与FFU台数", Keywords: "jiejingshi cleanroom ffu"},
				{Code: "JJFFU", Title: "吊顶FFU阵列均布", Desc: "框选吊顶区域自动均布FFU/HEPA模块并计算满布率", Keywords: "ffu hepa array"},
				{Code: "JJYC", Title: "洁净室跨门压差梯度", Desc: "标注相邻房间压差与气流箭头并自动预警不足5Pa", Keywords: "yacha gradient"},
				{Code: "KZFG", Title: "风管抗震支吊架布置", Desc: "支持点选风管多段线或两点，按GB 50981(9m/18m)自动布架", Keywords: "kangzhen fengguan seismic"},
				{Code: "KZSG", Title: "水管抗震支吊架布置", Desc: "支持点选水管多段线或两点，按GB 50981(12m/24m)自动布架", Keywords: "kangzhen shuiguan seismic"},
				{Code: "KZJS", Title: "抗震水平力与BOM", Desc: "按6~9度设防烈度计算抗震支架水平力并统计全图支架表+CSV", Keywords: "kangzhen bom"},
				{Code: "ZSJS", Title: "噪声衰减与消声器", Desc: "风机噪声管路衰减预测、消声器长度选型与多声源分贝叠加", Keywords: "zaosheng xiaoshengqi noise"},
				{Code: "ZSNR", Title: "房间NR噪声曲线校核", Desc: "支持自定义8倍频程输入或设备典型频谱，精确评定NR等级", Keywords: "nr nc octave noise"},
				{Code: "RGK", Title: "围护结构K值防结露", Desc: "按GB 50176算多层墙体传热系数K值与内表面防结露验算", Keywords: "regong kzhi jielu thermal"},
				{Code: "RGLD", Title: "管道防结露保温厚", Desc: "计算冷冻水管与低温风管防结露最小保温厚度及标准选用值", Keywords: "baowen fangjielu cond"},
			},
		},
		{
			ID: "hydronic", Name: "12. 专项水力热源冷库", Expanded: false,
			Commands: []CommandItem{
				{Code: "SLPH", Title: "水力平衡与平衡阀Kv", Desc: "多并联支路水力不平衡率(<=15%)校核与平衡阀Kv选型+CSV", Keywords: "shuili pingheng kv"},
				{Code: "FSQ", Title: "分集水器尺寸与详图", Desc: "计算分集水器筒径与长度并直接生成带接管与仪表详图", Keywords: "fenjishuiqi manifold"},
				{Code: "LQT", Title: "冷却塔水量与补水", Desc: "计算冷却塔排热量、循环水量及蒸发/飘水/排污总补水量", Keywords: "lengqueta tower"},
				{Code: "LMCZ", Title: "VRV冷媒安全浓度", Desc: "GB 50736/GB9237 R410A/R32多联机冷媒泄漏浓度强条校核", Keywords: "lengmei xielou safety"},
				{Code: "BHRQ", Title: "板式换热器LMTD选型", Desc: "计算逆流对数平均温差LMTD、换热面积与一二次侧水量", Keywords: "banhuan lmtd"},
				{Code: "GWRP", Title: "热水管热膨胀补偿", Desc: "计算碳钢/铜管/PPR热伸长量与波纹补偿器组数", Keywords: "repengzhang buchangqi"},
				{Code: "GLF", Title: "锅炉房耗气与烟囱", Desc: "核算燃气锅炉耗气量、烟气量、烟囱DN与软化水箱容积", Keywords: "guolufang boiler"},
				{Code: "LKFH", Title: "冷库容积冷负荷估算", Desc: "高/中/低温冷库容积冷负荷与制冷机组选配负荷估算", Keywords: "lengku coldroom"},
				{Code: "ZXD", Title: "弹簧减振器隔振选型", Desc: "按设备重量与转速计算频率比、静变形与隔振效率", Keywords: "jianzhenqi vibration"},
				{Code: "FLPH", Title: "风管支路阻力平衡", Desc: "校核并联风管阻力不平衡率并给出调节阀/缩径建议", Keywords: "fengguan pingheng"},
				{Code: "DWJS", Title: "冷凝水管管径选型", Desc: "按GB 50736表8.5.12由空调冷量自动匹配冷凝水管DN并标注", Keywords: "lengningshui condensate"},
				{Code: "FGBZ2", Title: "双线风管中心线提取", Desc: "自动配对平行双线风管外壁提取精确中心线(支持BIM翻模)", Keywords: "zhongxinxian tiqu centerline"},
			},
		},
		{
			ID: "blocks", Name: "13. 图块与施工大样库", Expanded: false,
			Commands: []CommandItem{
				{Code: "HVBLK", Title: "463图块与详图浏览器", Desc: "分类搜索并一键插入350+图块、40套详图与10张多海拔焓湿图", Keywords: "tukuai xiangtu block dxf"},
				{Code: "DYFCU", Title: "风机盘管接管大样", Desc: "插入风机盘管吊装与供回水/冷凝水存水弯安装大样", Keywords: "dayang fcu"},
				{Code: "DYFHV", Title: "防火阀穿墙支架大样", Desc: "插入70/280度防火阀穿防火墙独立支吊架安装大样", Keywords: "dayang fanghuofa"},
				{Code: "DYPUMP", Title: "水泵减振与配管大样", Desc: "插入循环水泵惰性基座、弹簧减振及进出口配管大样", Keywords: "dayang pump"},
				{Code: "DYFSQ", Title: "分集水器与旁通大样", Desc: "插入分集水器及电动压差旁通阀安装大样", Keywords: "dayang fenjishuiqi"},
				{Code: "DYLQT", Title: "冷却塔基础与平衡管", Desc: "插入多台冷却塔屋面基础及集水盘连通平衡管大样", Keywords: "dayang lengqueta"},
				{Code: "DYPYF", Title: "排烟风机软接百叶大样", Desc: "插入280度消防排烟风机软接、防火阀与防雨百叶大样", Keywords: "dayang paiyan"},
				{Code: "DYDN", Title: "地暖地面构造剖面大样", Desc: "插入低温热水地板辐射采暖地面保温与盘管构造大样", Keywords: "dayang dinuan"},
				{Code: "DYSRQ", Title: "散热器恒温阀接管大样", Desc: "插入散热器安装与高阻恒温阀TRV接管大样", Keywords: "dayang sanreqi"},
				{Code: "DYKZ", Title: "抗震支架45度斜撑大样", Desc: "插入GB 50981单双管侧向/纵向抗震斜撑安装大样", Keywords: "dayang kangzhen"},
				{Code: "DYTG", Title: "防水套管穿墙大样", Desc: "插入02S404刚性/柔性防水套管穿地下室外墙大样", Keywords: "dayang taoguan"},
				{Code: "DYXSQ", Title: "消声器独立吊架大样", Desc: "插入阻抗复合片式消声器独立承重吊架安装大样", Keywords: "dayang xiaoshengqi"},
				{Code: "DYVRV", Title: "多联机分歧管存油弯", Desc: "插入VRV分歧管水平安装与立管存油弯施工大样", Keywords: "dayang vrv"},
				{Code: "DYPZX", Title: "闭式膨胀罐定压大样", Desc: "插入闭式隔膜膨胀罐定压补水装置配管大样", Keywords: "dayang pengzhang"},
				{Code: "DYCH", Title: "冷水机组抽管检修大样", Desc: "插入水冷冷水机组配管与抽管检修空间预留大样", Keywords: "dayang chiller"},
				{Code: "DYAHU", Title: "空调箱负压水封大样", Desc: "插入组合式空调机组AHU功能段与负压深水封大样", Keywords: "dayang ahu"},
			},
		},
		{
			ID: "pro", Name: "14. CAD效率与系统设置", Expanded: false,
			Commands: []CommandItem{
				{Code: "PLHB", Title: "直线圆弧智能合并", Desc: "一键将分散直线、圆弧、多段线按容差合并为连续多段线", Keywords: "hebing pedit join"},
				{Code: "WZSH", Title: "暖通文字格式刷", Desc: "一键刷取源文字的样式、字高、图层与宽高比", Keywords: "geshishua match text"},
				{Code: "WZZG", Title: "批量改字高与宽高比", Desc: "框选文字批量统一修改模型空间字高与0.75国标宽高比", Keywords: "zigao height"},
				{Code: "WZTZ", Title: "框选文字批量替换", Desc: "在框选范围内批量查找替换管径、标高、房间名文字", Keywords: "tihuan find replace"},
				{Code: "MJLE", Title: "闭合面积标注与累加", Desc: "框选闭合多段线/圆在重心自动标面积并汇总总面积", Keywords: "mianji leijia area"},
				{Code: "KBTJ", Title: "图块数量统计表+CSV", Desc: "分类统计全图或框选图块数量，生成CAD表并导出CSV", Keywords: "tukuai tongji block count"},
				{Code: "KTH", Title: "图块批量替换", Desc: "框选或全图批量替换旧图块，完整保留位置/转角/比例", Keywords: "tukuai tihuan replace block"},
				{Code: "TXJX", Title: "管线转角直角清理", Desc: "连续点选相交管线一键零半径直角清理(自动关捕捉)", Keywords: "zhijiao fillet"},
				{Code: "SYBX", Title: "审图修订云线与编号", Desc: "快速绘制规范波浪修订云线及三角形审改编号标志", Keywords: "shentu yunxian cloud"},
				{Code: "BLTZ", Title: "多对象原地缩放旋转", Desc: "绕每个对象自身中心原地独立缩放或旋转，零捕捉偏移", Keywords: "suofang xuanzhuan scale rotate"},
				{Code: "TCGL", Title: "分专业图层一键切换", Desc: "极速切换全开/仅风系统/仅水系统/仅防排烟/仅设备图层", Keywords: "tuceng qiehuan layer"},
				{Code: "HVSET", Title: "全局比例与默认设置", Desc: "设置出图比例(1:50~1:500)、字高、默认风管/水管与侧栏自启", Keywords: "shezhi bili settings"},
				{Code: "HVLAY", Title: "一键初始化国标图层", Desc: "按GB/T 50114创建全套暖通专业图层、线型与文字样式", Keywords: "tuceng init layers"},
				{Code: "HV", Title: "CAD内置总览对话框", Desc: "打开CAD原生DCL全功能导航窗口", Keywords: "zonglan dialog"},
				{Code: "HVPANEL", Title: "呼出/重连侧边拖窗", Desc: "在CAD内呼出或前置暖通设计院CAD插件侧边常驻拖窗", Keywords: "tuochuang panel dock"},
				{Code: "HVAUTO", Title: "开关启动自动弹侧栏", Desc: "设置打开CAD时是否自动弹出侧边拖窗面板", Keywords: "zidong startup auto"},
				{Code: "HVMENU", Title: "加载CAD菜单与工具栏", Desc: "加载顶部[暖通设计院]下拉菜单与左侧原生兜底工具栏", Keywords: "caidan toolbar menu"},
				{Code: "HVENC", Title: "编码诊断与切换", Desc: "查看当前UTF-8/GBK编码状态并支持手动切换", Keywords: "bianma utf8 gbk"},
				{Code: "HVRELOAD", Title: "重新加载插件模块", Desc: "无需重启CAD，热重载全部18个核心暖通模块", Keywords: "chongzai reload"},
				{Code: "HVDIAG", Title: "插件运行环境自检", Desc: "一键诊断CAD版本、编码、侧边拖窗、图库与工作站路径状态", Keywords: "zijian zhenduan diag"},
				{Code: "HVHELP", Title: "打开离线使用说明书", Desc: "打开可实时检索全部142项命令的离线中文说明书", Keywords: "shuoming help manual"},
			},
		},
	}
}

// TotalCatalogCommands counts unique commands across all categories.
func TotalCatalogCommands(groups []CategoryGroup) int {
	seen := make(map[string]bool)
	for _, g := range groups {
		for _, c := range g.Commands {
			seen[strings.ToUpper(c.Code)] = true
		}
	}
	return len(seen)
}

// FilterCatalog filters categories/commands by search query (case-insensitive substring match
// against Code, Title, Desc, Keywords, and category Name).
func FilterCatalog(groups []CategoryGroup, query string) []CommandItem {
	q := strings.ToLower(strings.TrimSpace(query))
	if q == "" {
		return nil
	}
	tokens := strings.Fields(q)
	var out []CommandItem
	seen := make(map[string]bool)
	for _, g := range groups {
		catLow := strings.ToLower(g.Name)
		for _, c := range g.Commands {
			if seen[c.Code] {
				continue
			}
			hay := strings.ToLower(c.Code + " " + c.Title + " " + c.Desc + " " + c.Keywords + " " + catLow)
			ok := true
			for _, tok := range tokens {
				if !strings.Contains(hay, tok) {
					ok = false
					break
				}
			}
			if ok {
				seen[c.Code] = true
				out = append(out, c)
			}
		}
	}
	return out
}
