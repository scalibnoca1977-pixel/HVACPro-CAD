;;; ============================================================================
;;; 暖通设计院CAD插件 - 02_settings.lsp
;;; 系统总览导航 (HV/HVAC)、全局参数设置 (HVSET)、国标图层一键初始化 (HVLAY)、
;;; 侧边拖窗自启控制 (HVAUTO)、环境自检诊断 (HVDIAG)、编码诊断切换 (HVENC)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. 全局默认工程参数初始化
;; ----------------------------------------------------------------------------

(defun hvac:init-defaults ()
  (if (null *hvac-scale*)      (setq *hvac-scale* 100.0))     ;; 默认出图比例 1:100
  (if (null *hvac-text-h*)     (setq *hvac-text-h* 3.0))      ;; 图纸打印字高 3.0mm (1:100即300)
  (if (null *hvac-textstyle*)  (setq *hvac-textstyle* "HVAC_TEXT"))
  (if (null *hvac-duct-sys*)   (setq *hvac-duct-sys* "SF"))
  (if (null *hvac-duct-shape*) (setq *hvac-duct-shape* "RECT"))
  (if (null *hvac-duct-w*)     (setq *hvac-duct-w* 800.0))
  (if (null *hvac-duct-h*)     (setq *hvac-duct-h* 400.0))
  (if (null *hvac-duct-el*)    (setq *hvac-duct-el* 3.20))    ;; 中心标高(m)
  (if (null *hvac-duct-align*) (setq *hvac-duct-align* "C"))  ;; C=中心 L=左齐 R=右齐
  (if (null *hvac-duct-ins*)   (setq *hvac-duct-ins* 0.0))    ;; 保温厚(mm)
  (if (null *hvac-duct-q*)     (setq *hvac-duct-q* 5000.0))   ;; 风量(m3/h)
  (if (null *hvac-pipe-sys*)   (setq *hvac-pipe-sys* "LDG"))
  (if (null *hvac-pipe-dn*)    (setq *hvac-pipe-dn* 50))
  (if (null *hvac-pipe-el*)    (setq *hvac-pipe-el* 3.10))
  (if (null *hvac-pipe-gap*)   (setq *hvac-pipe-gap* 150.0))  ;; 多管绘制间距(mm)
  (if (null *hvac-pipe-cnt*)   (setq *hvac-pipe-cnt* 2))      ;; 默认双管(供回水)
  (if (null *hvac-tag-prefix*) (setq *hvac-tag-prefix* "FCU-"))
  (if (null *hvac-tag-num*)    (setq *hvac-tag-num* 1))
  (if (null *hvac-riser-num*)  (setq *hvac-riser-num* 1))
  (if (null *hvac-auto-panel-init*)
    (progn
      (setq *hvac-auto-panel* T)
      (setq *hvac-auto-panel-init* T)
    )
  )
  (hvac:load-config)
)

(defun hvac:config-path ()
  (if (and *hvac-root* (> (strlen *hvac-root*) 0))
    (strcat *hvac-root* "hvac_config.cfg")
    nil
  )
)

(defun hvac:save-config (/ p f)
  (if (and (setq p (hvac:config-path)) (setq f (open p "w")))
    (progn
      (write-line (strcat "SCALE=" (hvac:num-str *hvac-scale* 1)) f)
      (write-line (strcat "TEXTH=" (hvac:num-str *hvac-text-h* 2)) f)
      (write-line (strcat "DUCT_SYS=" *hvac-duct-sys*) f)
      (write-line (strcat "DUCT_W=" (hvac:num-str *hvac-duct-w* 0)) f)
      (write-line (strcat "DUCT_H=" (hvac:num-str *hvac-duct-h* 0)) f)
      (write-line (strcat "DUCT_EL=" (hvac:num-str *hvac-duct-el* 2)) f)
      (write-line (strcat "DUCT_ALIGN=" *hvac-duct-align*) f)
      (write-line (strcat "PIPE_SYS=" *hvac-pipe-sys*) f)
      (write-line (strcat "PIPE_DN=" (itoa *hvac-pipe-dn*)) f)
      (write-line (strcat "PIPE_EL=" (hvac:num-str *hvac-pipe-el* 2)) f)
      (write-line (strcat "PIPE_GAP=" (hvac:num-str *hvac-pipe-gap* 0)) f)
      (write-line (strcat "AUTO_PANEL=" (if *hvac-auto-panel* "1" "0")) f)
      (close f)
      T
    )
    nil
  )
)

(defun hvac:load-config (/ p f line eqp k v)
  (if (and (setq p (hvac:config-path)) (findfile p) (setq f (open p "r")))
    (progn
      (while (setq line (read-line f))
        (if (setq eqp (hvac:str-pos "=" line))
          (progn
            (setq k (substr line 1 (1- eqp))
                  v (substr line (1+ eqp)))
            (cond
              ((= k "SCALE")      (if (> (atof v) 0.0) (setq *hvac-scale* (atof v))))
              ((= k "TEXTH")      (if (> (atof v) 0.0) (setq *hvac-text-h* (atof v))))
              ((= k "DUCT_SYS")   (setq *hvac-duct-sys* v))
              ((= k "DUCT_W")     (if (> (atof v) 0.0) (setq *hvac-duct-w* (atof v))))
              ((= k "DUCT_H")     (if (> (atof v) 0.0) (setq *hvac-duct-h* (atof v))))
              ((= k "DUCT_EL")    (setq *hvac-duct-el* (atof v)))
              ((= k "DUCT_ALIGN") (if (member v '("C" "L" "R")) (setq *hvac-duct-align* v)))
              ((= k "PIPE_SYS")   (setq *hvac-pipe-sys* v))
              ((= k "PIPE_DN")    (if (> (atoi v) 0) (setq *hvac-pipe-dn* (atoi v))))
              ((= k "PIPE_EL")    (setq *hvac-pipe-el* (atof v)))
              ((= k "PIPE_GAP")   (if (> (atof v) 0.0) (setq *hvac-pipe-gap* (atof v))))
              ((= k "AUTO_PANEL") (setq *hvac-auto-panel* (/= v "0")))
            )
          )
        )
      )
      (close f)
    )
  )
)

(defun hvac:th ()
  ;; 当前出图比例下的图纸模型空间字高
  (* (float *hvac-text-h*) (float *hvac-scale*))
)

(defun hvac:print-banner (mod-cnt enc)
  (princ "\n========================================================================")
  (princ (strcat "\n  暖通设计院CAD插件 v" *hvac-version* " 已就绪 (" (itoa mod-cnt) "个模块 | 142项专业功能 | 编码:" (strcase enc) ")"))
  (princ (strcat "\n  当前比例 1:" (itoa (fix *hvac-scale*)) " | 侧边常驻拖窗: HVPANEL(呼出) HVAUTO(自启开关) HV(内嵌总览)"))
  (princ "\n  高频核心: FD(风管) FDLJ(风管连接) SG(水管) SGZD(交叉打断) FK(风口) DTCL(底图变灰)")
  (princ "\n  计算图库: HXTU(矢量焓湿图) HXSTUDIO(焓湿图工作站) HVBLK(463图库) PYJS/JYJS HVDIAG(自检)")
  (princ "\n========================================================================")
  (princ)
)

;; ----------------------------------------------------------------------------
;; 2. 命令: HVLAY - 一键创建全套国标暖通图层
;; ----------------------------------------------------------------------------

(defun c:HVLAY (/ item cnt)
  (hvac:begin-cmd)
  (setq cnt 0)
  (foreach item *hvac-std-layers*
    (hvac:ensure-layer (nth 0 item) (nth 1 item) (nth 2 item) (nth 3 item))
    (setq cnt (1+ cnt))
  )
  (hvac:ensure-textstyle *hvac-textstyle*)
  (princ (strcat "\n[暖通设计院CAD插件] 已初始化/检查 " (itoa cnt) " 个国标暖通图层 (GB/T 50114-2010)。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 3. 命令: HVSET - 全局参数、出图比例与侧边拖窗自启设置
;; ----------------------------------------------------------------------------

(defun c:HVSET (/ dcl-id res sc-list sc-idx new-sc new-th new-w new-h new-el new-dn new-ap)
  (hvac:init-defaults)
  (setq sc-list '("50" "100" "150" "200" "300" "500"))
  (setq new-ap *hvac-auto-panel*)
  (setq dcl-id (hvac:open-dialog "hvac_settings"))
  (if dcl-id
    (progn
      (hvac:populate-list "ed_scale_pop" sc-list)
      (setq sc-idx (hvac:list-index (itoa (fix *hvac-scale*)) sc-list))
      (set_tile "ed_scale_pop" (if sc-idx (itoa sc-idx) "1"))
      (set_tile "ed_scale" (itoa (fix *hvac-scale*)))
      (set_tile "ed_texth" (hvac:num-str *hvac-text-h* 1))
      (set_tile "ed_duct_w" (itoa (fix *hvac-duct-w*)))
      (set_tile "ed_duct_h" (itoa (fix *hvac-duct-h*)))
      (set_tile "ed_duct_el" (hvac:num-str *hvac-duct-el* 2))
      (set_tile "ed_pipe_dn" (itoa *hvac-pipe-dn*))
      (set_tile "ed_pipe_gap" (itoa (fix *hvac-pipe-gap*)))
      (set_tile "chk_autopanel" (if *hvac-auto-panel* "1" "0"))
      (action_tile "ed_scale_pop" "(set_tile \"ed_scale\" (nth (atoi $value) sc-list))")
      (action_tile "accept"
        (strcat
          "(setq new-sc (atof (get_tile \"ed_scale\"))"
          "      new-th (atof (get_tile \"ed_texth\"))"
          "      new-w  (atof (get_tile \"ed_duct_w\"))"
          "      new-h  (atof (get_tile \"ed_duct_h\"))"
          "      new-el (atof (get_tile \"ed_duct_el\"))"
          "      new-dn (atoi (get_tile \"ed_pipe_dn\"))"
          "      new-ap (= (get_tile \"chk_autopanel\") \"1\")"
          "      *hvac-pipe-gap* (max 50.0 (atof (get_tile \"ed_pipe_gap\"))))"
          "(done_dialog 1)"
        )
      )
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (= res 1)
        (progn
          (if (> new-sc 0.0) (setq *hvac-scale* new-sc))
          (if (> new-th 0.0) (setq *hvac-text-h* new-th))
          (if (> new-w 0.0)  (setq *hvac-duct-w* new-w))
          (if (> new-h 0.0)  (setq *hvac-duct-h* new-h))
          (setq *hvac-duct-el* new-el)
          (if (> new-dn 0)   (setq *hvac-pipe-dn* new-dn))
          (setq *hvac-auto-panel* new-ap)
          (hvac:save-config)
          (princ (strcat "\n[暖通设计院CAD插件] 参数已更新并保存: 比例 1:" (itoa (fix *hvac-scale*))
                         " | 字高 " (hvac:num-str *hvac-text-h* 1) "mm | 默认风管 "
                         (itoa (fix *hvac-duct-w*)) "x" (itoa (fix *hvac-duct-h*))
                         " | 默认水管 DN" (itoa *hvac-pipe-dn*)
                         " | 启动自弹侧边拖窗:" (if *hvac-auto-panel* "开" "关")))
        )
      )
    )
    ;; CLI 备用模式
    (progn
      (setq new-sc (getreal (strcat "\n请输入出图比例分母 <" (itoa (fix *hvac-scale*)) ">: ")))
      (if (and new-sc (> new-sc 0.0)) (setq *hvac-scale* new-sc))
      (setq new-th (getreal (strcat "\n请输入图纸打印字高(mm) <" (hvac:num-str *hvac-text-h* 1) ">: ")))
      (if (and new-th (> new-th 0.0)) (setq *hvac-text-h* new-th))
      (hvac:save-config)
      (princ (strcat "\n[暖通设计院CAD插件] 已更新比例 1:" (itoa (fix *hvac-scale*))))
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 4. 命令: HVAUTO - 开关打开CAD时自动弹出侧边常驻拖窗
;; ----------------------------------------------------------------------------

(defun c:HVAUTO (/ ans)
  (hvac:init-defaults)
  (princ (strcat "\n当前打开CAD自动显示侧边拖窗状态: " (if *hvac-auto-panel* "开启 (On)" "关闭 (Off)")))
  (initget "On Off")
  (setq ans (getkword "\n设置启动自动弹出侧边拖窗 [开启(On)/关闭(Off)] <On>: "))
  (cond
    ((= ans "Off")
     (setq *hvac-auto-panel* nil)
     (hvac:save-config)
     (princ "\n[HVAUTO] 已关闭随CAD自动弹出侧边拖窗 (随时输入 HVPANEL 手动呼出)。")
    )
    ((or (= ans "On") (null ans))
     (setq *hvac-auto-panel* T)
     (hvac:save-config)
     (if hvac:launch-panel (hvac:launch-panel))
     (princ "\n[HVAUTO] 已开启随CAD自动显示侧边拖窗。")
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 5. 命令: HVDIAG - 插件运行环境、侧边拖窗、图库与数据库一键健康自检
;; ----------------------------------------------------------------------------

(defun c:HVDIAG (/ p-panel p-studio p-blk p-city mnu-ok)
  (hvac:init-defaults)
  (setq p-panel  (if hvac:resolve-panel-exe (hvac:resolve-panel-exe) nil)
        p-studio (or (findfile (strcat *hvac-root* "studio/HVACPro_Studio_x64.exe"))
                     (findfile (strcat *hvac-root* "studio/HVACPro_Studio_x86.exe")))
        p-blk    (or (findfile (strcat *hvac-root* "library/" *hvac-encoding* "/block_index.csv"))
                     (findfile (strcat *hvac-root* "library/block_index.csv")))
        p-city   (or (findfile (strcat *hvac-root* "database/" *hvac-encoding* "/cities_358.csv"))
                     (findfile (strcat *hvac-root* "database/cities_358.csv")))
        mnu-ok   (if (menugroup "HVACPRO") "已加载" "未加载(输入 HVMENU 加载)"))
  (princ "\n================ 暖通设计院CAD插件 运行环境自检报告 ================")
  (princ (strcat "\n  插件版本 : v" *hvac-version* " | 命令总数: " (itoa (hvac:catalog-count)) " 项"))
  (princ (strcat "\n  CAD版本  : ACADVER=" (if (getvar "ACADVER") (getvar "ACADVER") "未知")
                 " | LISPSYS=" (if (getvar "LISPSYS") (itoa (getvar "LISPSYS")) "无(ANSI)")
                 " | 当前编码=" (strcase *hvac-encoding*)))
  (princ (strcat "\n  安装目录 : " (if *hvac-root* *hvac-root* "未检测到")))
  (princ (strcat "\n  侧边拖窗 : " (if p-panel (strcat "就绪 (" p-panel ")") "未找到可执行文件")
                 " | 自启=" (if *hvac-auto-panel* "开" "关")))
  (princ (strcat "\n  原生菜单 : " mnu-ok " | 当前比例 1:" (itoa (fix *hvac-scale*))))
  (princ (strcat "\n  焓湿工作站: " (if p-studio "就绪 (HXSTUDIO)" "未找到")))
  (princ (strcat "\n  DXF图块库 : " (if p-blk "就绪 (HVBLK 463份)" "未找到")))
  (princ (strcat "\n  358城气象 : " (if p-city "就绪 (HXCITY 完整库)" "使用内置40城")))
  (princ "\n====================================================================")
  (princ)
)

;; ----------------------------------------------------------------------------
;; 6. 命令: HVENC - 编码检测与手动切换
;; ----------------------------------------------------------------------------

(defun c:HVENC (/ ans)
  (princ (strcat "\n当前运行编码: " (strcase *hvac-encoding*)
                 " | ACADVER=" (if (getvar "ACADVER") (getvar "ACADVER") "未知")
                 " | LISPSYS=" (if (getvar "LISPSYS") (itoa (getvar "LISPSYS")) "未定义(旧版CAD)")))
  (initget "Auto UTF8 GBK")
  (setq ans (getkword "\n选择编码模式 [自动(Auto)/UTF8/GBK] <Auto>: "))
  (cond
    ((= ans "UTF8") (setq *hvac-force-encoding* "utf8") (hvac:bootstrap))
    ((= ans "GBK")  (setq *hvac-force-encoding* "gbk")  (hvac:bootstrap))
    ((= ans "Auto") (setq *hvac-force-encoding* nil)    (hvac:bootstrap))
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 7. 命令: HV / HVAC - 简洁工程风内置主功能导航面板 (142项专业功能)
;; ----------------------------------------------------------------------------

(setq *hvac-cmd-catalog*
  '(
    ("1. 风管系统"
      ("FD    - 绘制双线风管 (矩形/圆/左中右对齐)" . "FD")
      ("FDS   - 单线中心线批量转双线风管"         . "FDS")
      ("FDLJ  - 风管L型自动弯头 / T型三通连接"    . "FDLJ")
      ("FDWT  - 绘制标准风管弯头"                 . "FDWT")
      ("FDST  - 绘制风管三通 / 四通"              . "FDST")
      ("FDBJ  - 绘制风管变径大小头 / 天圆地方"    . "FDBJ")
      ("FDBW  - 风管一键添加 / 删除保温层(含弧)"  . "FDBW")
      ("FDLG  - 绘制立风管及上下方向符号"         . "FDLG")
      ("FDRG  - 绘制波纹软风管"                   . "FDRG")
      ("FDFW  - 风管局部翻弯绕梁避让"             . "FDFW")
      ("FDJY  - 一键绘制消声静压箱"               . "FDJY")
      ("FDFL  - 风管标准模数法兰分节线"           . "FDFL")
      ("FDED  - 编辑风管尺寸重绘 / 风管刷"        . "FDED")
    )
    ("2. 风口阀门与设备"
      ("FK    - 布置9种国标风口 (支持旋转对齐)"   . "FK")
      ("FKJB  - 房间风口智能矩形均布"             . "FKJB")
      ("FVAL  - 插入防火阀/调节阀/消声器(多段对齐)" . "FVAL")
      ("FP    - 风机盘管 (FCU) 选型与布置"        . "FP")
      ("FJ    - 插入空调机组 / 风机 / 水泵库"     . "FJ")
      ("SBJC  - 快速绘制设备混凝土基础"           . "SBJC")
      ("PYAN  - 绘制排烟阀手动执行机构按钮"       . "PYAN")
      ("FKLG  - 风口与多段主风管自动连支管"       . "FKLG")
    )
    ("3. 水管采暖与多联机"
      ("SG    - 绘制单管 / 双管 / 三管水管"       . "SG")
      ("SGLJ  - 水管支干管正交/45度自动连接"      . "SGLJ")
      ("SGLG  - 布置水管立管并自动递增编号"       . "SGLG")
      ("SVAL  - 插入水阀/Y滤/平衡阀(多段对齐)"    . "SVAL")
      ("SRQ   - 散热器按负荷选型并沿窗布置"       . "SRQ")
      ("DNPG  - 无自交规范回字形/蛇形地暖盘管"    . "DNPG")
      ("VRV   - 多联机布置 / 冷媒管 / 分歧管"     . "VRV")
      ("SGZD  - 直线/多段线交叉遮挡打断与跨弧"    . "SGZD")
      ("SGTG  - 绘制穿墙套管与预留洞口"           . "SGTG")
    )
    ("4. 暖通专业计算"
      ("FLJS  - 风管水力计算与国标截面选型"       . "FLJS")
      ("SLJS  - 空调/采暖水管水力与管径计算"      . "SLJS")
      ("FHJS  - 房间冷热负荷与新风快速估算"       . "FHJS")
      ("HXJS  - 湿空气焓湿图状态点计算器"         . "HXJS")
      ("SBJS  - 水泵扬程 / 风机功率 / 膨胀水箱"   . "SBJS")
    )
    ("5. 防排烟专项(GB51251)"
      ("PYJS  - 机械排烟量 / 补风量 / Vmax计算"   . "PYJS")
      ("JYJS  - 机械加压送风量计算与查表校核"     . "JYJS")
      ("ZRPY  - 自然排烟开窗面积与储烟仓计算"     . "ZRPY")
      ("FYSC  - 30m保护半径核查与强条自检"        . "FYSC")
    )
    ("6. 专业标注与编号"
      ("FDBZ  - 风管智能引出标注"                 . "FDBZ")
      ("SGBZ  - 水管管径 / 标高 / 坡度标注"       . "SGBZ")
      ("GXBZ  - 管综管底净高与梁底净空校核标注"   . "GXBZ")
      ("FJBZ  - 房间面积 / 通风量批量标注"        . "FJBZ")
      ("FKBZ  - 风口与设备规格引注"               . "FKBZ")
      ("BGBZ  - 标高符号绘制与批量升降标高"       . "BGBZ")
      ("FLJT  - 气流 / 水流方向箭头"              . "FLJT")
      ("SBBH  - 设备 / 风口递增编号标注"          . "SBBH")
      ("BZDQ  - TEXT/MTEXT标注文字一键对齐整理"   . "BZDQ")
    )
    ("7. 系统图与原理图"
      ("XTPY  - 防排烟立管系统图一键生成"         . "XTPY")
      ("XTLRY - 冷热源机房水系统原理图生成"       . "XTLRY")
      ("XTCN  - 采暖 / 空调水立管系统图生成"      . "XTCN")
      ("XTVRV - 多联机 (VRV) 系统原理图生成"      . "XTVRV")
    )
    ("8. 材料统计与设计说明"
      ("CLFG  - 风管面积 / 钢板厚度统计+CSV"      . "CLFG")
      ("CLSG  - 水管分系统管径长度统计+CSV"       . "CLSG")
      ("CLSB  - 设备 / 风口 / 阀门材料表+CSV"     . "CLSB")
      ("CLTJ  - 通用图元总长度与闭合面积统计"     . "CLTJ")
      ("SJSM  - 一键生成国标暖通设计说明"         . "SJSM")
    )
    ("9. 管井校核与底图工具"
      ("GJJC  - 多楼层管井对齐与风速校核"         . "GJJC")
      ("CGJC  - LINE/多段线重管重线检测与清理"    . "CGJC")
      ("TZKD  - 提资预留洞口汇总表+CSV"           . "TZKD")
      ("DTCL  - 建筑底图(含块内实体)深度变灰锁定" . "DTCL")
      ("Z0    - 全图 / 框选 Z 轴一键归零"         . "Z0")
      ("ZTTH  - 批量字体替换与问号修复"           . "ZTTH")
      ("QLTU  - 深度清图与垃圾清理"               . "QLTU")
      ("TCGB  - 点选关闭图层"                     . "TCGB")
      ("TCGD  - 框选孤立图层"                     . "TCGD")
      ("TCKQ  - 全开并解锁所有图层"               . "TCKQ")
      ("TCJD  - 点选冻结图层"                     . "TCJD")
      ("TCCZ  - 一键仅显示暖通图层 (H-*)"         . "TCCZ")
      ("WZJS  - 图面数字批量求和与加减乘除"       . "WZJS")
      ("TKCR  - 国标图框插入与图纸目录生成"       . "TKCR")
    )
    ("10. 焓湿图与空气处理"
      ("HXSTUDIO - 启动专业焓湿图与计算工作站"    . "HXSTUDIO")
      ("HXTU  - CAD直接绘制矢量焓湿图(双坐标)"    . "HXTU")
      ("HXPT  - 六模式湿空气14项全参数求解"       . "HXPT")
      ("HXMIX - 两股空气绝热混合与结雾校核"       . "HXMIX")
      ("HXYC  - 夏季一次回风(W-C-L-O-N)全流程"    . "HXYC")
      ("HXEC  - 夏季二次回风(零再热)节能过程"     . "HXEC")
      ("HXFP  - 新风+风机盘管(DOAS+FCU)过程"      . "HXFP")
      ("HXDONG - 冬季加热与等温/等焓加湿计算"     . "HXDONG")
      ("HXZL  - 转轮除湿+后表冷低露点工艺"        . "HXZL")
      ("HXHR  - 全热/显热回收(ERV/HRV)与防霜"     . "HXHR")
      ("HXADP - 表冷器机器露点ADP与旁通系数"      . "HXADP")
      ("HXCITY - 中国358城气象参数查询与落点"     . "HXCITY")
    )
    ("11. 洁净抗震声学热工"
      ("JJJS  - GB50073 洁净室风量与FFU计算"      . "JJJS")
      ("JJFFU - 洁净室吊顶FFU/HEPA阵列均布"       . "JJFFU")
      ("JJYC  - 洁净室跨门压差梯度校核与箭头"     . "JJYC")
      ("KZFG  - GB50981 风管抗震支吊架自动布置"   . "KZFG")
      ("KZSG  - GB50981 水管抗震支吊架自动布置"   . "KZSG")
      ("KZJS  - 抗震支架水平力计算与BOM+CSV"      . "KZJS")
      ("ZSJS  - 空调系统噪声叠加与消声器选型"     . "ZSJS")
      ("ZSNR  - 房间8倍频程 NR 噪声曲线精准校核"  . "ZSNR")
      ("RGK   - GB50176 多层墙体K值与结露验算"    . "RGK")
      ("RGLD  - 冷冻水管/风管防结露最小保温厚"    . "RGLD")
    )
    ("12. 专项水力热源冷库"
      ("SLPH  - 多支路水力平衡与平衡阀Kv计算"     . "SLPH")
      ("FSQ   - 分集水器筒体尺寸计算与详图"       . "FSQ")
      ("LQT   - 冷却塔循环量与蒸发排污补水量"     . "LQT")
      ("LMCZ  - 多联机冷媒泄漏安全浓度强条校核"   . "LMCZ")
      ("BHRQ  - 板式换热器LMTD与换热面积选型"     . "BHRQ")
      ("GWRP  - 热水管网热伸长量与补偿器核算"     . "GWRP")
      ("GLF   - 锅炉房耗气/烟囱/软化水箱核算"     . "GLF")
      ("LKFH  - 高/中/低温冷库容积冷负荷估算"     . "LKFH")
      ("ZXD   - 水泵风机弹簧减振器隔振率选型"     . "ZXD")
      ("FLPH  - 风管多支路阻力平衡校核"           . "FLPH")
      ("DWJS  - GB50736 冷凝水管管径自动选型"     . "DWJS")
      ("FGBZ2 - 平行双线风管中线自动配对提取"     . "FGBZ2")
    )
    ("13. 463图块与施工大样库"
      ("HVBLK - 浏览插入463份DXF图块/详图/焓湿图" . "HVBLK")
      ("DYFCU - 风机盘管吊装及接管大样图"         . "DYFCU")
      ("DYFHV - 防火阀穿防火墙独立支架大样"       . "DYFHV")
      ("DYPUMP - 循环水泵减振基础与配管大样"      . "DYPUMP")
      ("DYFSQ - 分集水器及压差旁通大样"           . "DYFSQ")
      ("DYLQT - 冷却塔屋面基础与平衡管大样"       . "DYLQT")
      ("DYPYF - 消防排烟风机软接与防雨百叶大样"   . "DYPYF")
      ("DYDN  - 地板辐射采暖地面构造剖面大样"     . "DYDN")
      ("DYSRQ - 散热器安装与恒温阀接管大样"       . "DYSRQ")
      ("DYKZ  - 机电抗震支吊架45度斜撑大样"       . "DYKZ")
      ("DYTG  - 穿墙刚性/柔性防水套管大样"        . "DYTG")
      ("DYXSQ - 阻抗复合消声器独立吊架大样"       . "DYXSQ")
      ("DYVRV - 多联机分歧管与立管存油弯大样"     . "DYVRV")
      ("DYPZX - 闭式膨胀罐定压补水配管大样"       . "DYPZX")
      ("DYCH  - 冷水机组配管与抽管检修大样"       . "DYCH")
      ("DYAHU - 组合式空调机组负压水封大样"       . "DYAHU")
    )
    ("14. CAD效率与系统设置"
      ("PLHB  - 直线圆弧多段线智能合并"           . "PLHB")
      ("WZSH  - 暖通文字样式字高格式刷"           . "WZSH")
      ("WZZG  - 批量统一修改文字字高与宽高比"     . "WZZG")
      ("WZTZ  - 框选文字批量查找与替换"           . "WZTZ")
      ("MJLE  - 闭合房间面积自动标注与累加"       . "MJLE")
      ("KBTJ  - 图块数量分类统计表+CSV导出"       . "KBTJ")
      ("KTH   - 图块批量替换(框选/全图保位)"      . "KTH")
      ("TXJX  - 管线转角一键零半径直角清理"       . "TXJX")
      ("SYBX  - 审图意见修订云线与编号标记"       . "SYBX")
      ("BLTZ  - 多对象原地独立缩放旋转(无捕捉偏)" . "BLTZ")
      ("TCGL  - 风/水/防排烟/设备图层极速切换"    . "TCGL")
      ("HVPANEL - 呼出/前置侧边常驻拖窗面板"      . "HVPANEL")
      ("HVAUTO - 开关打开CAD自动弹出侧边拖窗"     . "HVAUTO")
      ("HVSET - 系统全局比例与默认参数设置"       . "HVSET")
      ("HVLAY - 一键初始化全套国标暖通图层"       . "HVLAY")
      ("HVMENU - 加载顶部暖通菜单与左侧工具栏"    . "HVMENU")
      ("HVENC - 编码模式诊断与切换"               . "HVENC")
      ("HVRELOAD - 热重载全部插件模块"            . "HVRELOAD")
      ("HVDIAG - 插件运行环境与路径一键自检"      . "HVDIAG")
      ("HVHELP - 打开离线中文交互式说明书"        . "HVHELP")
    )
  )
)

(defun hvac:run-cmd-by-name (cmd-name / fn-sym)
  (if (and cmd-name (> (strlen cmd-name) 0))
    (progn
      (setq fn-sym (read (strcat "c:" cmd-name)))
      (if (and fn-sym (eval fn-sym))
        (eval (list fn-sym))
        (princ (strcat "\n[暖通设计院CAD插件] 未找到命令函数: " cmd-name))
      )
    )
  )
)

(defun hvac:catalog-count (/ tot cat)
  (setq tot 0)
  (foreach cat *hvac-cmd-catalog*
    (setq tot (+ tot (length (cdr cat))))
  )
  tot
)

(defun c:HV (/ dcl-id cat-names cur-cat cur-items res chosen-cmd)
  (hvac:init-defaults)
  (setq cat-names (mapcar 'car *hvac-cmd-catalog*))
  (setq cur-cat 0 chosen-cmd nil)
  (setq dcl-id (hvac:open-dialog "hvac_main"))
  (if dcl-id
    (progn
      (hvac:populate-list "lst_cat" cat-names)
      (set_tile "lst_cat" "0")
      (setq cur-items (cdr (nth 0 *hvac-cmd-catalog*)))
      (hvac:populate-list "lst_cmd" (mapcar 'car cur-items))
      (set_tile "lst_cmd" "0")
      (set_tile "txt_info" (strcat "比例 1:" (itoa (fix *hvac-scale*))
                                   " | 编码:" (strcase *hvac-encoding*)
                                   " | 侧栏自启:" (if *hvac-auto-panel* "开" "关")
                                   " | 共" (itoa (hvac:catalog-count)) "项专业功能"))
      (action_tile "lst_cat"
        (strcat
          "(setq cur-cat (atoi $value))"
          "(setq cur-items (cdr (nth cur-cat *hvac-cmd-catalog*)))"
          "(hvac:populate-list \"lst_cmd\" (mapcar 'car cur-items))"
          "(set_tile \"lst_cmd\" \"0\")"
        )
      )
      (action_tile "lst_cmd"
        "(if (= $reason 4) (progn (setq chosen-cmd (cdr (nth (atoi $value) cur-items))) (done_dialog 1)))"
      )
      (action_tile "btn_run"
        "(setq chosen-cmd (cdr (nth (atoi (get_tile \"lst_cmd\")) cur-items))) (done_dialog 1)"
      )
      (action_tile "btn_panel" "(setq chosen-cmd \"HVPANEL\") (done_dialog 1)")
      (action_tile "btn_set" "(setq chosen-cmd \"HVSET\") (done_dialog 1)")
      (action_tile "btn_lay" "(setq chosen-cmd \"HVLAY\") (done_dialog 1)")
      (action_tile "cancel"  "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if (and (= res 1) chosen-cmd)
        (hvac:run-cmd-by-name chosen-cmd)
      )
    )
    ;; 如果 DCL 不可用则在命令行打印完整快捷键列表
    (progn
      (princ "\n--- 暖通设计院CAD插件 常用快捷键 ---")
      (foreach cat *hvac-cmd-catalog*
        (princ (strcat "\n[" (car cat) "]"))
        (foreach item (cdr cat)
          (princ (strcat "\n  " (car item)))
        )
      )
    )
  )
  (princ)
)

(defun c:HVAC () (c:HV))

(princ)
