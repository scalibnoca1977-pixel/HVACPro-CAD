;;; ============================================================================
;;; GeekLab 暖通社 - 21_audit_plot_calc_ai.lsp
;;; 模块 07 / 08 / 09 / 10: 节能与单位换算、智能审图定位、批量识框出图、AI自然语言助手 (11个命令)
;;; 模块 07 (2项): JNJS(暖通节能与投资回收期计算), DWHS(暖通工程全能单位换算)
;;; 模块 08 (3项): STJC(智能综合审图自检), STDW(审图问题清单一键定位), SBHD(平面图与设备表一致性核对)
;;; 模块 09 (5项): TKSB(自动识别图框图号图名), TQXG(批量修改图签信息), TZML(自动生成图纸目录),
;;;                PLDY(批量识别图框打印PDF), TZCF(按图框批量拆分独立DWG)
;;; 模块 10 (1项): HVAI(GeekLab AI Agent 自然语言智能设计助手 — 离线解析+预览确认+一键UNDO)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 模块 07 扩展: 节能投资回收期计算 (JNJS) 与 工程全能单位换算 (DWHS)
;; ----------------------------------------------------------------------------

(defun hvac:calc-energy-saving (cool-kw cop-old cop-new hours price capex / p-old p-new save-kw save-kwh save-rmb co2-ton payback)
  ;; 纯函数节能计算: 返回 alist (POLD PNEW SAVEKW SAVEKWH SAVERMB CO2TON PAYBACK)
  (setq p-old (/ (float cool-kw) (max 0.5 (float cop-old)))
        p-new (/ (float cool-kw) (max 0.5 (float cop-new)))
        save-kw (- p-old p-new)
        save-kwh (* save-kw (float hours))
        save-rmb (* save-kwh (float price))
        ;; 全国电网平均排放因子约 0.5703 kgCO2/kWh
        co2-ton (/ (* save-kwh 0.5703) 1000.0)
        payback (if (> save-rmb 1e-3) (/ (float capex) save-rmb) 999.0))
  (list
    (cons "POLD" p-old)
    (cons "PNEW" p-new)
    (cons "SAVEKW" save-kw)
    (cons "SAVEKWH" save-kwh)
    (cons "SAVERMB" save-rmb)
    (cons "CO2TON" co2-ton)
    (cons "PAYBACK" payback)
  )
)

;; 命令 172: JNJS - 暖通系统节能、年节电量、减碳量与静态投资回收期计算
(defun c:JNJS (/ q cop1 cop2 hrs price capex r rows pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n--- GeekLab 暖通社: 节能改造与投资回收期计算器 (JNJS) ---")
  (setq q     (cond ((getreal "\n系统设计冷/热负荷 Q(kW) <1000>: ")) (1000.0))
        cop1  (cond ((getreal "\n原方案综合能效 COP/IPLV <4.2>: ")) (4.2))
        cop2  (cond ((getreal "\n节能方案综合能效 COP/IPLV <5.8>: ")) (5.8))
        hrs   (cond ((getreal "\n年等效满负荷运行小时数(h/年) <1200>: ")) (1200.0))
        price (cond ((getreal "\n综合电价(元/kWh) <0.85>: ")) (0.85))
        capex (cond ((getreal "\n方案增量投资(万元) <35>: ")) (35.0)))
  (setq r (hvac:calc-energy-saving q cop1 cop2 hrs price (* capex 10000.0)))
  (princ (strcat "\n[JNJS] 原耗电功率: " (hvac:num-str (hvac:alist-get "POLD" r 0.0) 1)
                 " kW -> 节能后: " (hvac:num-str (hvac:alist-get "PNEW" r 0.0) 1)
                 " kW (降载 " (hvac:num-str (hvac:alist-get "SAVEKW" r 0.0) 1) " kW)"))
  (princ (strcat "\n       年节电量: " (hvac:num-str (hvac:alist-get "SAVEKWH" r 0.0) 0)
                 " kWh/年 | 年省电费: " (hvac:num-str (/ (hvac:alist-get "SAVERMB" r 0.0) 10000.0) 2)
                 " 万元/年 | 年减碳: " (hvac:num-str (hvac:alist-get "CO2TON" r 0.0) 1)
                 " 吨CO2 | 静态回收期: " (hvac:num-str (hvac:alist-get "PAYBACK" r 0.0) 2) " 年"))
  (setq rows
    (list
      (list "设计负荷与运行小时" (strcat (hvac:num-str q 0) " kW / " (hvac:num-str hrs 0) " h/年"))
      (list "方案能效对比 (COP/IPLV)" (strcat (hvac:num-str cop1 2) " -> " (hvac:num-str cop2 2)))
      (list "功率对比 (kW)" (strcat (hvac:num-str (hvac:alist-get "POLD" r 0.0) 1) " -> " (hvac:num-str (hvac:alist-get "PNEW" r 0.0) 1)))
      (list "年节电量 (kWh/年)" (hvac:num-str (hvac:alist-get "SAVEKWH" r 0.0) 0))
      (list "年节省电费 (万元/年)" (hvac:num-str (/ (hvac:alist-get "SAVERMB" r 0.0) 10000.0) 2))
      (list "年减少碳排放 (吨CO2/年)" (hvac:num-str (hvac:alist-get "CO2TON" r 0.0) 1))
      (list "静态投资回收期 (年)" (hvac:num-str (hvac:alist-get "PAYBACK" r 0.0) 2))
    )
  )
  (if (setq pt (getpoint "\n点选插入节能经济分析表 [回车跳过]: "))
    (hvac:draw-table pt "暖通空调系统节能与投资回收期分析表 (GeekLab JNJS)"
      '("评价指标" "计算结果") '(38 42) rows "H-TABLE")
  )
  (initget "Yes No")
  (if (= (getkword "\n是否导出节能分析报告 CSV? [Yes/No] <No>: ") "Yes")
    (if (setq csv-p (getfiled "导出节能分析报告 (CSV)" "GeekLab_节能分析表.csv" "csv" 1))
      (hvac:write-csv csv-p '("评价指标" "计算结果") rows)
    )
  )
  (hvac:end-cmd)
)

(defun hvac:unit-convert (cat val / v)
  ;; 纯函数暖通工程常用单位换算: 返回 alist 换算结果表
  (setq v (float val))
  (cond
    ((= cat "PRESS") ;; 输入 kPa
     (list (cons "Pa" (* v 1000.0))
           (cons "kPa" v)
           (cons "MPa" (/ v 1000.0))
           (cons "bar" (/ v 100.0))
           (cons "mH2O" (/ v 9.80665))
           (cons "mmH2O" (* (/ v 9.80665) 1000.0))
           (cons "psi" (* v 0.1450377)))
    )
    ((= cat "FLOW") ;; 输入 m3/h
     (list (cons "m3/h" v)
           (cons "L/s" (/ v 3.6))
           (cons "L/min" (/ (* v 1000.0) 60.0))
           (cons "CFM" (* v 0.588578))
           (cons "GPM(US)" (* v 4.40287)))
    )
    ((= cat "POWER") ;; 输入 kW
     (list (cons "kW" v)
           (cons "W" (* v 1000.0))
           (cons "RT(美国冷吨)" (/ v 3.51685))
           (cons "kcal/h" (* v 859.845))
           (cons "BTU/h" (* v 3412.14))
           (cons "HP(冷匹)" (/ v 2.5)))
    )
    ((= cat "TEMP") ;; 输入 C
     (list (cons "C" v)
           (cons "F" (+ (* v 1.8) 32.0))
           (cons "K" (+ v 273.15)))
    )
    (T nil)
  )
)

;; 命令 173: DWHS - 暖通全能工程单位换算器 (压力/流量/冷量功率/温度)
(defun c:DWHS (/ cat val res pair rows pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Press Flow Power Temp")
  (setq cat (getkword "\n单位类别 [压力kPa(Press)/流量m3h(Flow)/功率冷量kW(Power)/温度C(Temp)] <Power>: "))
  (if (null cat) (setq cat "Power"))
  (setq val (cond
              ((= cat "Press") (cond ((getreal "\n输入压力值 (kPa) <100>: ")) (100.0)))
              ((= cat "Flow")  (cond ((getreal "\n输入流量值 (m3/h) <10000>: ")) (10000.0)))
              ((= cat "Power") (cond ((getreal "\n输入功率/冷量值 (kW) <351.7>: ")) (351.7)))
              (T               (cond ((getreal "\n输入摄氏温度 (C) <26>: ")) (26.0)))
            ))
  (setq res (hvac:unit-convert (strcase cat) val) rows nil)
  (princ (strcat "\n--- GeekLab 暖通工程单位换算 (" cat ") ---"))
  (foreach pair res
    (princ (strcat "\n  " (hvac:str-pad-right (car pair) 16) " = " (hvac:num-str (cdr pair) 3)))
    (setq rows (append rows (list (list (car pair) (hvac:num-str (cdr pair) 3)))))
  )
  (if (setq pt (getpoint "\n点选插入单位换算表 [回车跳过]: "))
    (hvac:draw-table pt (strcat "暖通工程单位换算表 (" cat ")") '("单位" "换算数值") '(26 26) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 模块 08: 智能图纸校核与双击定位 (STJC, STDW, SBHD)
;; ----------------------------------------------------------------------------

(defun hvac:audit-add-issue (cat sev handle pt desc)
  (setq *hvac-audit-issues*
    (append *hvac-audit-issues*
      (list (list (1+ (length *hvac-audit-issues*)) cat sev handle pt desc))))
)

;; 命令 174: STJC - 综合智能审图自检 (重号/重叠字/旧项目名/未闭合区域/错字/图层规范)
(defun c:STJC (/ old-proj ss i j ent ed etype txt lay cen bb h sc
                 texts polys a b parsed groups pre grp res dups hits
                 placeholders ph rows ins-pt csv-p lay-aud item pair rule iss)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq *hvac-audit-issues* nil)
  (princ "\n====================================================================")
  (princ "\n[STJC] GeekLab 暖通社 智能图纸综合审图自检 (出图前一键扫描)")
  (princ "\n====================================================================")
  (setq old-proj (getstring T "\n输入需排查的旧项目残留名称 (回车仅检查通用占位符 XXX/待定/某项目): "))
  (setq lay-aud (hvac:ensure-layer "GL-AUDIT" 1 "Continuous" 35)
        sc (if *hvac-scale* (float *hvac-scale*) 100.0))

  ;; 收集文字与多段线
  (setq texts nil polys nil)
  (if (setq ss (ssget "X" '((0 . "TEXT,MTEXT"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent)
              txt (hvac:ent-text-str ent)
              h   (cdr (assoc 5 ed))
              lay (strcase (cdr (assoc 8 ed)))
              bb  (hvac:ent-bbox ent)
              cen (hvac:ent-center ent))
        (if (and cen (> (strlen txt) 0))
          (setq texts (cons (list ent h lay txt bb cen) texts))
        )
        (setq i (1+ i))
      )
    )
  )

  ;; 检查 1: 编号重复检查
  (setq groups nil)
  (foreach item texts
    (setq parsed (hvac:parse-code-num (nth 3 item)))
    (if parsed
      (setq pre (car parsed)
            groups (hvac:alist-set pre (cons (cons (cdr parsed) item) (hvac:alist-get pre groups nil)) groups))
    )
  )
  (foreach grp groups
    (setq res (hvac:seq-check-nums (mapcar 'car (cdr grp)))
          dups (nth 0 res))
    (if dups
      (foreach pair (cdr grp)
        (if (member (car pair) dups)
          (progn
            (setq item (cdr pair))
            (hvac:audit-add-issue "编号重复" "高" (nth 1 item) (nth 5 item)
              (strcat "发现重复编号: " (nth 3 item)))
            (hvac:make-circle (nth 5 item) (* 4.5 sc) lay-aud nil)
          )
        )
      )
    )
  )

  ;; 检查 2: 重叠文字检测 (限制前 300 条以保持极速)
  (setq i 0)
  (while (< i (min 300 (length texts)))
    (setq a (nth i texts) j (1+ i))
    (while (< j (min 300 (length texts)))
      (setq b (nth j texts))
      (if (and (hvac:bbox-overlap-p (nth 4 a) (nth 4 b) -20.0)
               (< (length *hvac-audit-issues*) 120))
        (progn
          (hvac:audit-add-issue "文字重叠" "中" (nth 1 a) (nth 5 a)
            (strcat "重叠: [" (substr (nth 3 a) 1 (min 15 (strlen (nth 3 a)))) "] 与 ["
                    (substr (nth 3 b) 1 (min 15 (strlen (nth 3 b)))) "]"))
          (hvac:make-circle (nth 5 a) (* 3.5 sc) lay-aud nil)
        )
      )
      (setq j (1+ j))
    )
    (setq i (1+ i))
  )

  ;; 检查 3: 旧项目名称残留、占位符与错别字/废止规范
  (setq placeholders '("XXX" "待定" "待补" "某项目" "示例项目" "????"))
  (if (> (strlen old-proj) 0) (setq placeholders (cons old-proj placeholders)))
  (foreach item texts
    (setq txt (nth 3 item))
    (foreach ph placeholders
      (if (hvac:str-ipos ph txt)
        (progn
          (hvac:audit-add-issue "残留/占位" "高" (nth 1 item) (nth 5 item)
            (strcat "命中[" ph "]: " (substr txt 1 (min 28 (strlen txt)))))
          (hvac:make-circle (nth 5 item) (* 5.0 sc) lay-aud nil)
        )
      )
    )
    (setq hits (hvac:typo-check-str txt))
    (foreach rule hits
      (hvac:audit-add-issue "错字/规范" "中" (nth 1 item) (nth 5 item) (nth 2 rule))
      (hvac:make-circle (nth 5 item) (* 4.0 sc) lay-aud nil)
    )
  )

  ;; 检查 4: 未闭合区域 (接近闭合但忘记封闭的多段线，首尾距 1~500mm)
  (if (setq ss (ssget "X" '((0 . "LWPOLYLINE"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent))
        (if (not (hvac:lwpoly-closed-p ent))
          (progn
            (setq polys (hvac:lwpoly-verts ent))
            (if (>= (length polys) 3)
              (if (and (> (distance (car polys) (last polys)) 1.0)
                       (< (distance (car polys) (last polys)) 500.0))
                (progn
                  (hvac:audit-add-issue "未闭合区" "中" (cdr (assoc 5 ed)) (hvac:3d0 (car polys))
                    (strcat "近似闭合多段线存在缺口 " (hvac:num-str (distance (car polys) (last polys)) 1) " mm"))
                  (hvac:make-circle (hvac:3d0 (car polys)) (* 4.0 sc) lay-aud nil)
                )
              )
            )
          )
        )
        (setq i (1+ i))
      )
    )
  )

  ;; 检查 5: 暖通专业对象误画在 0 层或 Defpoints 层
  (if (setq ss (ssget "X" '((8 . "DEFPOINTS"))))
    (if (> (sslength ss) 0)
      (progn
        (setq ent (ssname ss 0) cen (hvac:ent-center ent))
        (hvac:audit-add-issue "图层规范" "低" (cdr (assoc 5 (entget ent))) (if cen cen '(0.0 0.0 0.0))
          (strcat "Defpoints 非打印层存在 " (itoa (sslength ss)) " 个实体，请核查避免漏打"))
      )
    )
  )

  (if (null *hvac-audit-issues*)
    (princ "\n[STJC] 恭喜! 综合审图自检全部通过，未发现明显异常问题!")
    (progn
      (princ (strcat "\n[STJC] 综合审图共检出 " (itoa (length *hvac-audit-issues*)) " 项待核查问题 (已标红圈):"))
      (setq rows nil)
      (foreach iss *hvac-audit-issues*
        (princ (strcat "\n  #" (itoa (nth 0 iss)) " [" (nth 1 iss) "/" (nth 2 iss) "] " (nth 5 iss)))
        (setq rows (append rows (list (list (itoa (nth 0 iss)) (nth 1 iss) (nth 2 iss) (nth 3 iss) (nth 5 iss)))))
      )
      (princ "\n  提示: 输入 STDW 可在问题清单中一键缩放定位到任意问题位置!")
      (if (setq ins-pt (getpoint "\n点选插入综合审图问题清单表 [回车跳过]: "))
        (hvac:draw-table ins-pt "GeekLab 智能图纸校核问题清单 (STJC)"
          '("序号" "类别" "级别" "句柄" "问题描述") '(10 16 10 16 52) rows lay-aud)
      )
      (initget "Yes No")
      (if (= (getkword "\n是否导出审图问题报告 CSV? [Yes/No] <No>: ") "Yes")
        (if (setq csv-p (getfiled "导出审图问题清单 (CSV)" "GeekLab_审图问题清单.csv" "csv" 1))
          (hvac:write-csv csv-p '("序号" "类别" "严重度" "实体句柄" "问题描述") rows)
        )
      )
      (initget "Yes No")
      (if (= (getkword "\n是否立即打开问题定位浏览器 (STDW) 逐条定位? [Yes/No] <Yes>: ") "No")
        nil
        (c:STDW)
      )
    )
  )
  (hvac:end-cmd)
)

;; 命令 175: STDW - 审图问题清单可视化定位器 (选中/双击任意问题立即 ZOOM 定位!)
(defun c:STDW (/ dcl-id items iss sel-idx target pt sc res)
  (hvac:init-defaults)
  (if (null *hvac-audit-issues*)
    (princ "\n[STDW] 当前尚无审图问题记录，请先运行 STJC 执行综合审图自检。")
    (progn
      (setq sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            items nil)
      (foreach iss *hvac-audit-issues*
        (setq items (append items
                      (list (strcat "#" (itoa (nth 0 iss)) " [" (nth 1 iss) "/" (nth 2 iss) "] " (nth 5 iss)))))
      )
      (setq dcl-id (hvac:open-dialog "hvac_audit_nav"))
      (if dcl-id
        (progn
          (hvac:populate-list "aud_list" items)
          (set_tile "aud_list" "0")
          (set_tile "aud_stat" (strcat "共检出 " (itoa (length items)) " 项问题 — 选中后点[立即定位]或双击跳转"))
          (setq sel-idx 0)
          (action_tile "aud_list" "(setq sel-idx (atoi $value)) (if (= $reason 4) (done_dialog 2))")
          (action_tile "btn_zoom" "(setq sel-idx (atoi (get_tile \"aud_list\"))) (done_dialog 2)")
          (action_tile "cancel"   "(done_dialog 0)")
          (setq res (start_dialog))
          (unload_dialog dcl-id)
          (if (and (= res 2) (>= sel-idx 0) (< sel-idx (length *hvac-audit-issues*)))
            (progn
              (setq target (nth sel-idx *hvac-audit-issues*)
                    pt (nth 4 target))
              (if pt
                (progn
                  (command "_.ZOOM" "_C" pt (* 45.0 sc))
                  (princ (strcat "\n[STDW] 已定位至问题 #" (itoa (nth 0 target)) ": " (nth 5 target)))
                )
              )
            )
          )
        )
        ;; 无 DCL 时的纯命令行回退定位
        (progn
          (setq sel-idx (cond ((getint (strcat "\n输入要定位的问题序号 (1~" (itoa (length *hvac-audit-issues*)) ") <1>: "))) (1)))
          (if (and (>= sel-idx 1) (<= sel-idx (length *hvac-audit-issues*)))
            (progn
              (setq target (nth (1- sel-idx) *hvac-audit-issues*) pt (nth 4 target))
              (if pt (command "_.ZOOM" "_C" pt (* 45.0 sc)))
            )
          )
        )
      )
    )
  )
  (princ)
)

;; 命令 176: SBHD - 平面图与设备表/系统图设备编号数量一致性双向核对
(defun hvac:collect-equip-tags (ss / i ent txt parsed key res)
  ;; 收集选区内全部典型设备编号 (如 FCU-01, AHU-1, PF-2, PYF-1) 并按前缀计数
  (setq res nil i 0)
  (if ss
    (while (< i (sslength ss))
      (setq ent (ssname ss i) txt (hvac:ent-text-str ent)
            parsed (hvac:parse-code-num txt))
      (if parsed
        (progn
          (setq key (strcat (car parsed) (itoa (cdr parsed))))
          (setq res (hvac:alist-set key (1+ (hvac:alist-get key res 0)) res))
        )
      )
      (setq i (1+ i))
    )
  )
  res
)

(defun c:SBHD (/ ss-plan ss-tbl plan-map tbl-map all-keys k c1 c2 rows diff-cnt pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[SBHD] 第一步: 请框选【平面图】区域的设备编号文字: ")
  (if (setq ss-plan (ssget '((0 . "TEXT,MTEXT"))))
    (progn
      (princ "\n[SBHD] 第二步: 请框选【设备表或系统图】区域的设备编号文字: ")
      (if (setq ss-tbl (ssget '((0 . "TEXT,MTEXT"))))
        (progn
          (setq plan-map (hvac:collect-equip-tags ss-plan)
                tbl-map  (hvac:collect-equip-tags ss-tbl)
                all-keys (hvac:list-unique (append (mapcar 'car plan-map) (mapcar 'car tbl-map)))
                rows nil diff-cnt 0)
          (foreach k (hvac:sort-strings all-keys)
            (setq c1 (hvac:alist-get k plan-map 0)
                  c2 (hvac:alist-get k tbl-map 0))
            (if (/= c1 c2) (setq diff-cnt (1+ diff-cnt)))
            (setq rows (append rows
                         (list (list k (itoa c1) (itoa c2)
                                     (cond
                                       ((= c1 c2) "一致")
                                       ((= c2 0)  "表内漏项!")
                                       ((= c1 0)  "平面漏绘!")
                                       (T         "数量不一致!"))))))
          )
          (princ (strcat "\n[SBHD] 核对完成: 共比对 " (itoa (length all-keys))
                         " 项设备编号 | 差异项: " (itoa diff-cnt) " 项。"))
          (if (and rows (setq pt (getpoint "\n点选插入平面图与设备表核对清单 [回车跳过]: ")))
            (hvac:draw-table pt "平面图与设备表/系统图设备一致性核对表 (GeekLab SBHD)"
              '("设备编号" "平面数量" "表/系统数量" "核对结论")
              '(24 16 18 22) rows "GL-AUDIT")
          )
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 模块 09: 自动识图框、批改图签、图纸目录、批量 PDF 与拆图 (TKSB, TQXG, TZML, PLDY, TZCF)
;; ----------------------------------------------------------------------------

(defun hvac:detect-paper-size (w h / long short best-err best-res
                                     scales papers sc p pname pl ps
                                     err sc-f target-l target-s)
  ;; 根据图框长短边尺寸与常用出图比例精确匹配国标 ISO 216 标准图幅 (A0/A1/A2/A3/A4)
  ;; 优先匹配 1:100 / 1:50 / 1:150 / 1:200 / 1:1 等设计院标准比例，兼容加长图幅
  (setq long (max (float w) (float h))
        short (min (float w) (float h)))
  (if (<= short 10.0)
    (list "自定义" 100)
    (progn
      (setq scales '(100 50 150 200 1 20 25 250 500 1000)
            papers '(("A0" 1189.0 841.0)
                     ("A1" 841.0 594.0)
                     ("A2" 594.0 420.0)
                     ("A3" 420.0 297.0)
                     ("A4" 297.0 210.0))
            best-err 999.0
            best-res nil)
      ;; 1. 优先用标准双边尺寸精确匹配 (误差 < 6%)
      (foreach sc scales
        (setq sc-f (float sc))
        (foreach p papers
          (setq pname (car p)
                target-l (* (cadr p) sc-f)
                target-s (* (caddr p) sc-f)
                err (+ (/ (abs (- long target-l)) target-l)
                       (/ (abs (- short target-s)) target-s)))
          (if (< err (- best-err 0.005))
            (setq best-err err
                  best-res (list pname sc))
          )
        )
      )
      ;; 2. 若为加长图幅(如 A1+1/4、A1+1/2，短边匹配标准图幅且长边略大)，按短边定图幅与比例
      (if (or (null best-res) (> best-err 0.08))
        (progn
          (setq best-err 999.0)
          (foreach sc scales
            (setq sc-f (float sc))
            (foreach p papers
              (setq pname (car p)
                    target-l (* (cadr p) sc-f)
                    target-s (* (caddr p) sc-f)
                    err (/ (abs (- short target-s)) target-s))
              (if (and (>= long (* 0.92 target-l))
                       (<= long (* 2.55 target-l))
                       (< err (- best-err 0.005)))
                (setq best-err err
                      best-res (list pname sc))
              )
            )
          )
        )
      )
      (if best-res
        best-res
        (list "A1" (fix (max 1.0 (hvac:round (/ long 841.0)))))
      )
    )
  )
)

(defun hvac:scan-frames (/ ss i ent ed etype bb w h ratio frames pts
                           txts tx tpt tstr x0 y0 x1 y1 dwg-no dwg-name
                           sz-info sorted-frames item fidx res f)
  ;; 扫描模型空间全部标准图框 (闭合矩形 LWPOLYLINE >= 10000x6000 或含框/FRAME/TK 的 INSERT)
  ;; 返回有序列表: ((ent p1 p2 paper scale dwg-no dwg-name) ...)
  (setq frames nil txts nil)
  ;; 预收集所有文字用于从图框右下角图签区自动提取图号/图名
  (if (setq ss (ssget "X" '((0 . "TEXT,MTEXT"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) tpt (hvac:ent-center ent) tstr (hvac:ent-text-str ent))
        (if (and tpt (> (strlen tstr) 0))
          (setq txts (cons (list tpt tstr ent) txts))
        )
        (setq i (1+ i))
      )
    )
  )
  ;; 1. 查找闭合矩形多段线图框 (长宽比 1.25~2.6, 边长 >= 10000mm 或图层含 TK/FRAME/图框)
  (if (setq ss (ssget "X" '((0 . "LWPOLYLINE"))))
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent))
        (if (and (hvac:ent-closed-p ent) (= (length (hvac:lwpoly-verts ent)) 4))
          (progn
            (setq bb (hvac:ent-bbox ent)
                  w (- (caadr bb) (caar bb))
                  h (- (cadadr bb) (cadar bb))
                  ratio (if (> (min w h) 1.0) (/ (max w h) (min w h)) 0.0))
            (if (and (>= (max w h) 8000.0) (>= ratio 1.2) (<= ratio 2.8)
                     (or (>= (max w h) 20000.0)
                         (hvac:str-ipos "TK" (cdr (assoc 8 ed)))
                         (hvac:str-ipos "FRAME" (cdr (assoc 8 ed)))
                         (hvac:str-ipos "图框" (cdr (assoc 8 ed)))))
              (setq frames (cons (list ent (car bb) (cadr bb)) frames))
            )
          )
        )
        (setq i (1+ i))
      )
    )
  )
  ;; 按空间阅读顺序 (从左到右、从上到下) 排序并提取图号与图名
  (setq sorted-frames
    (hvac:sort-reading-order
      (mapcar '(lambda (f) (list f (car (nth 1 f)) (cadr (nth 2 f)))) frames)
      15000.0
      "LR_TB"))

  (setq res nil fidx 1)
  (foreach f sorted-frames
    (setq ent (nth 0 f) x0 (car (nth 1 f)) y0 (cadr (nth 1 f))
          x1 (car (nth 2 f)) y1 (cadr (nth 2 f))
          w (- x1 x0) h (- y1 y0)
          sz-info (hvac:detect-paper-size w h)
          dwg-no "" dwg-name "")
    ;; 扫描右下角图签区域 (右 40% x 下 25%) 提取图号与图名
    (foreach tx txts
      (setq tpt (nth 0 tx) tstr (nth 1 tx))
      (if (and (>= (car tpt) (+ x0 (* 0.55 w))) (<= (car tpt) x1)
               (>= (cadr tpt) y0) (<= (cadr tpt) (+ y0 (* 0.30 h))))
        (cond
          ((and (= dwg-no "")
                (or (hvac:str-ipos "NT-" tstr) (hvac:str-ipos "KT-" tstr)
                    (hvac:str-ipos "HVAC-" tstr) (hvac:str-ipos "M-" tstr)
                    (hvac:str-ipos "图号" tstr)))
           (setq dwg-no (hvac:str-replace "图号:" "" (hvac:str-replace "图号：" "" tstr)))
          )
          ((and (= dwg-name "")
                (or (hvac:str-ipos "平面图" tstr) (hvac:str-ipos "系统图" tstr)
                    (hvac:str-ipos "大样图" tstr) (hvac:str-ipos "设计说明" tstr)
                    (hvac:str-ipos "原理图" tstr) (hvac:str-ipos "目录" tstr)))
           (setq dwg-name tstr)
          )
        )
      )
    )
    (if (= dwg-no "") (setq dwg-no (strcat "NT-" (hvac:zero-pad fidx 2))))
    (if (= dwg-name "") (setq dwg-name (strcat "暖通施工图-" (hvac:zero-pad fidx 2))))
    (setq res (append res (list (list ent (nth 1 f) (nth 2 f) (nth 0 sz-info) (nth 1 sz-info) dwg-no dwg-name)))
          fidx (1+ fidx))
  )
  res
)

;; 命令 177: TKSB - 自动识别图框、图幅、比例、图号与图名
(defun c:TKSB (/ frames f idx)
  (hvac:init-defaults)
  (setq frames (hvac:scan-frames))
  (if (null frames)
    (princ "\n[TKSB] 未识别到标准图框多段线。提示: 可用 TKCR 插入国标图框，或确保外框为闭合矩形 LWPOLYLINE。")
    (progn
      (princ (strcat "\n[TKSB] 共自动识别 " (itoa (length frames)) " 张图框 (已按左到右/上到下排序):"))
      (setq idx 1)
      (foreach f frames
        (princ (strcat "\n  [" (itoa idx) "] 图号: " (nth 5 f) " | 图名: " (nth 6 f)
                       " | 图幅: " (nth 3 f) " | 比例 1:" (itoa (nth 4 f))))
        (setq idx (1+ idx))
      )
    )
  )
  (princ)
)

;; 命令 178: TQXG - 批量修改所有图框图签信息 (含一键设设计日期为今天! 第一版20项 #17)
(defun c:TQXG (/ mode old-val new-val tag ss i ent ed txt new-txt cnt confirm)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Date Project Attrib Text")
  (setq mode (getkword "\n批量修改图签 [统一设计日期为今天(Date)/替换项目名称(Project)/改图框属性块标签(Attrib)/按关键词替换图签文字(Text)] <Date>: "))
  (if (null mode) (setq mode "Date"))
  (cond
    ((= mode "Date")
     (setq new-val (hvac:today-str))
     (princ (strcat "\n[TQXG 预览] 将把全图中包含日期/202x.xx.xx 的图签文字与 DATE 属性统一更新为今天: " new-val))
     (initget "Yes No")
     (setq confirm (getkword "\n确认执行批量修改? (支持一键 UNDO) [Yes/No] <Yes>: "))
     (if (or (null confirm) (= confirm "Yes"))
       (progn
         (setq cnt 0)
         ;; 1. 更新属性图块中的 DATE / 日期 标签
         (if (setq ss (ssget "X" '((0 . "INSERT") (66 . 1))))
           (progn
             (setq i 0)
             (while (< i (sslength ss))
               (setq cnt (+ cnt (hvac:set-block-attrib (ssname ss i) "DATE" new-val)
                                (hvac:set-block-attrib (ssname ss i) "日期" new-val)
                                (hvac:set-block-attrib (ssname ss i) "设计日期" new-val)))
               (setq i (1+ i))
             )
           )
         )
         ;; 2. 更新普通 TEXT/MTEXT 中的 "日期:xxxx" 或 "202x.xx"
         (if (setq ss (ssget "X" '((0 . "TEXT,MTEXT"))))
           (progn
             (setq i 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) ed (entget ent) txt (cdr (assoc 1 ed)))
               (if (or (hvac:str-ipos "设计日期" txt) (hvac:str-ipos "出图日期" txt)
                       (hvac:str-ipos "日期:" txt) (hvac:str-ipos "日期：" txt)
                       (and (>= (strlen txt) 7) (<= (strlen txt) 12)
                            (or (= (substr txt 1 3) "202") (= (substr txt 1 3) "201"))
                            (or (hvac:str-pos "." txt) (hvac:str-pos "-" txt) (hvac:str-pos "/" txt))))
                 (progn
                   (setq new-txt
                     (cond
                       ((hvac:str-ipos "设计日期" txt) (strcat "设计日期: " new-val))
                       ((hvac:str-ipos "出图日期" txt) (strcat "出图日期: " new-val))
                       ((or (hvac:str-ipos "日期:" txt) (hvac:str-ipos "日期：" txt)) (strcat "日期: " new-val))
                       (T new-val)
                     ))
                   (entmod (subst (cons 1 new-txt) (assoc 1 ed) ed))
                   (setq cnt (1+ cnt))
                 )
               )
               (setq i (1+ i))
             )
           )
         )
         (princ (strcat "\n[TQXG] 已将 " (itoa cnt) " 处图签设计日期统一修改为 " new-val " !"))
       )
     )
    )
    ((or (= mode "Project") (= mode "Text"))
     (setq old-val (getstring T "\n输入旧图签文字 / 旧项目名称: "))
     (setq new-val (getstring T "\n输入新图签文字 / 新项目名称: "))
     (if (and old-val (> (strlen old-val) 0))
       (progn
         (setq cnt 0)
         (if (setq ss (ssget "X" '((0 . "TEXT,MTEXT"))))
           (progn
             (setq i 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) ed (entget ent) txt (cdr (assoc 1 ed)))
               (if (hvac:str-pos old-val txt)
                 (progn
                   (entmod (subst (cons 1 (hvac:str-replace old-val new-val txt)) (assoc 1 ed) ed))
                   (setq cnt (1+ cnt))
                 )
               )
               (setq i (1+ i))
             )
           )
         )
         (princ (strcat "\n[TQXG] 已在全图替换 " (itoa cnt) " 处图签信息。"))
       )
     )
    )
    ((= mode "Attrib")
     (c:BKSX)
    )
  )
  (hvac:end-cmd)
)

;; 命令 179: TZML - 自动识别图框并生成国标图纸目录表 + Excel CSV (第一版20项 #19)
(defun c:TZML (/ frames rows idx f pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq frames (hvac:scan-frames))
  (if (null frames)
    (princ "\n[TZML] 未识别到标准图框，请先插入国标图框 (TKCR) 或确保图框为闭合多段线。")
    (progn
      (setq rows nil idx 1)
      (foreach f frames
        (setq rows (append rows
                     (list (list (itoa idx) (nth 5 f) (nth 6 f) (nth 3 f)
                                 (strcat "1:" (itoa (nth 4 f))) (hvac:today-str))))
              idx (1+ idx))
      )
      (princ (strcat "\n[TZML] 已自动识别 " (itoa (length rows)) " 张图纸生成目录。"))
      (if (setq pt (getpoint "\n点选插入国标图纸目录表位置 [回车跳过]: "))
        (hvac:draw-table pt "暖通空调施工图图纸目录 (GeekLab TZML)"
          '("序号" "图号" "图纸名称" "图幅" "比例" "日期")
          '(10 22 44 12 14 20) rows "H-TABLE")
      )
      (initget "Yes No")
      (if (= (getkword "\n是否导出图纸目录到 Excel CSV? [Yes/No] <Yes>: ") "No")
        nil
        (if (setq csv-p (getfiled "导出图纸目录 (CSV)" "GeekLab_图纸目录.csv" "csv" 1))
          (hvac:write-csv csv-p '("序号" "图号" "图纸名称" "图幅" "比例" "日期") rows)
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; 命令 180: PLDY - 自动识别全部混合尺寸图框并按 [图号_图名.pdf] 批量打印 PDF (第一版20项 #18)
(defun hvac:sanitize-filename (s / out bad)
  (setq out s)
  (foreach bad '("\\" "/" ":" "*" "?" "\"" "<" ">" "|" " ")
    (setq out (hvac:str-replace bad "_" out))
  )
  out
)

(defun c:PLDY (/ frames plotter ctb out-dir sample-f f p1 p2 paper dwg-no dwg-name
                 pdf-path paper-iso orient cnt confirm)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq frames (hvac:scan-frames))
  (if (null frames)
    (princ "\n[PLDY] 未自动识别到图框。请确认图框为闭合矩形 LWPOLYLINE (或用 TKCR 生成)。")
    (progn
      (princ (strcat "\n[PLDY 预览] 自动识别到 " (itoa (length frames)) " 张图框，支持 A0/A1/A2/A3 混合尺寸批量出图!"))
      (setq plotter (getstring T "\nPDF 打印机名称 <DWG To PDF.pc3>: "))
      (if (= plotter "") (setq plotter "DWG To PDF.pc3"))
      (setq ctb (getstring T "\n打印样式表 CTB <monochrome.ctb>: "))
      (if (= ctb "") (setq ctb "monochrome.ctb"))
      (setq sample-f (getfiled "指定 PDF 批量输出目录 (点击保存即可确定文件夹)"
                       (strcat (getvar "DWGPREFIX") "GeekLab_批量出图.pdf") "pdf" 1))
      (if sample-f
        (progn
          (setq out-dir (hvac:dir-of-file sample-f))
          (initget "Yes No")
          (setq confirm (getkword (strcat "\n确认批量输出 " (itoa (length frames)) " 份 PDF 至 " out-dir " ? [Yes/No] <Yes>: ")))
          (if (or (null confirm) (= confirm "Yes"))
            (progn
              (setq cnt 0)
              (foreach f frames
                (setq p1 (nth 1 f) p2 (nth 2 f)
                      paper (nth 3 f)
                      dwg-no (nth 5 f) dwg-name (nth 6 f)
                      orient (if (>= (- (car p2) (car p1)) (- (cadr p2) (cadr p1))) "_L" "_P")
                      paper-iso (cond
                                  ((= paper "A0") "ISO full bleed A0 (841.00 x 1189.00 MM)")
                                  ((= paper "A1") "ISO full bleed A1 (594.00 x 841.00 MM)")
                                  ((= paper "A2") "ISO full bleed A2 (420.00 x 594.00 MM)")
                                  (T              "ISO full bleed A3 (297.00 x 420.00 MM)")
                                )
                      pdf-path (strcat out-dir (hvac:sanitize-filename (strcat dwg-no "_" dwg-name)) ".pdf"))
                (hvac:osnap-off)
                (command "_.-PLOT" "_Y" "" plotter paper-iso "_M" orient "_N" "_W" p1 p2 "_F" "_C" "_Y" ctb "_Y" "_A" pdf-path "_N" "_Y")
                (hvac:osnap-restore)
                (setq cnt (1+ cnt))
                (princ (strcat "\n  [" (itoa cnt) "/" (itoa (length frames)) "] 已输出: " pdf-path))
              )
              (princ (strcat "\n[PLDY] 批量 PDF 出图完成! 共输出 " (itoa cnt) " 份图纸至 " out-dir))
            )
          )
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; 命令 181: TZCF - 按识别到的图框批量将多图 DWG 拆分为独立单张 DWG 文件
(defun c:TZCF (/ frames sample-f out-dir f p1 p2 dwg-no dwg-name dwg-path ss cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq frames (hvac:scan-frames))
  (if (null frames)
    (princ "\n[TZCF] 未识别到标准图框，无法自动拆图。")
    (if (setq sample-f (getfiled "指定拆分 DWG 输出文件夹 (点保存确定目录)"
                         (strcat (getvar "DWGPREFIX") "拆图输出.dwg") "dwg" 1))
      (progn
        (setq out-dir (hvac:dir-of-file sample-f) cnt 0)
        (foreach f frames
          (setq p1 (nth 1 f) p2 (nth 2 f)
                dwg-no (nth 5 f) dwg-name (nth 6 f)
                dwg-path (strcat out-dir (hvac:sanitize-filename (strcat dwg-no "_" dwg-name)) ".dwg"))
          (if (setq ss (ssget "_C" p1 p2))
            (progn
              (hvac:osnap-off)
              (command "_.-WBLOCK" dwg-path "" p1 ss "")
              ;; WBLOCK 会从当前图删除选中集，执行 OOPS 立即原地还原保持原图完整!
              (command "_.OOPS")
              (hvac:osnap-restore)
              (setq cnt (1+ cnt))
              (princ (strcat "\n  [" (itoa cnt) "] 已拆分单图: " dwg-path))
            )
          )
        )
        (princ (strcat "\n[TZCF] 批量拆图完成: 共拆分 " (itoa cnt) " 张独立 DWG (原图内容已完整保留)。"))
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 模块 10: GeekLab AI Agent 自然语言智能设计助手 (HVAI)
;; ----------------------------------------------------------------------------

(defun hvac:ai-parse-intent (prompt / p)
  ;; 离线自然语言意图解析引擎 (100% 确定性本地路由，零延迟零幻觉):
  ;; 返回 (CMD TITLE RISK EXPLANATION)
  (setq p (strcase (if prompt prompt "")))
  (cond
    ((or (and (hvac:str-ipos "编号" p) (or (hvac:str-ipos "重" p) (hvac:str-ipos "排序" p) (hvac:str-ipos "左到右" p) (hvac:str-ipos "上到下" p)))
         (hvac:str-ipos "RENUMBER" p))
     (list "BHCP" "设备编号按从左到右、从上到下重新编号" "批量修改(支持UNDO)" "将框选设备编号按空间阅读顺序统一重编，修改前二次预览确认"))

    ((or (and (hvac:str-ipos "面积" p) (or (hvac:str-ipos "统计" p) (hvac:str-ipos "办公" p) (hvac:str-ipos "房间" p) (hvac:str-ipos "EXCEL" p)))
         (hvac:str-ipos "识别房间" p))
     (list "FJSB" "房间识别、面积体积与负荷统计并导出 Excel" "生成表格/CSV" "自动识别闭合房间边界与名称，可按关键词(如办公室)筛选并导出 Excel CSV"))

    ((or (and (or (hvac:str-ipos "对比" p) (hvac:str-ipos "比较" p) (hvac:str-ipos "变化" p) (hvac:str-ipos "变更" p))
              (or (hvac:str-ipos "底图" p) (hvac:str-ipos "建筑" p) (hvac:str-ipos "两版" p) (hvac:str-ipos "房间" p)))
         (hvac:str-ipos "DIFF" p))
     (list "DTDB" "新旧建筑底图智能对比与变更区域高亮" "图层着色/标注" "绿标新增墙体门窗、红标已删构件、灰显无变化区域并输出变更汇总表"))

    ((or (and (hvac:str-ipos "设备表" p) (hvac:str-ipos "平面" p))
         (hvac:str-ipos "数量是否一致" p) (hvac:str-ipos "一致" p))
     (list "SBHD" "平面图与设备表/系统图设备数量一致性核对" "只读检查/出表" "双向核对平面图与设备表编号及数量，标记表内漏项与平面漏绘"))

    ((or (and (or (hvac:str-ipos "图框" p) (hvac:str-ipos "图签" p)) (or (hvac:str-ipos "日期" p) (hvac:str-ipos "今天" p) (hvac:str-ipos "项目" p)))
         (hvac:str-ipos "修改图签" p))
     (list "TQXG" "批量修改全部图框图签信息 (如设计日期设为今天)" "批量修改(支持UNDO)" "扫描全图属性图块与图签文字，预览确认后批量更新日期或项目名"))

    ((or (hvac:str-ipos "PDF" p) (hvac:str-ipos "批量打印" p) (hvac:str-ipos "批量出图" p))
     (list "PLDY" "自动识别全部图框并按图号图名批量输出 PDF" "文件输出(只读)" "自动识别 A0~A3 混合图框并按 [图号_图名.pdf] 批量出图"))

    ((or (hvac:str-ipos "图纸目录" p) (hvac:str-ipos "生成目录" p))
     (list "TZML" "自动识别图框生成标准图纸目录与 Excel" "生成表格/CSV" "扫描模型空间全部图框，提取图号/图名/图幅/比例生成目录"))

    ((or (hvac:str-ipos "拆图" p) (hvac:str-ipos "拆分" p))
     (list "TZCF" "按图框批量拆分独立 DWG 文件" "文件输出(原图保留)" "按各图框边界自动导出单张 DWG，原图完整保留"))

    ((or (hvac:str-ipos "审图" p) (hvac:str-ipos "校核" p) (hvac:str-ipos "全面检查" p) (hvac:str-ipos "查错" p))
     (list "STJC" "综合智能图纸校核与问题一键定位" "只读诊断/红圈" "一键扫描重号、重叠字、旧项目名、未闭合区与错字并支持双击定位"))

    ((or (hvac:str-ipos "灰显" p) (hvac:str-ipos "变灰" p) (hvac:str-ipos "置灰" p))
     (list "DTCL" "建筑底图一键深度灰显与锁定" "批量修改(支持UNDO)" "建筑图层、强改色实体及非暖通图块内部统一 8 号灰并锁定"))

    ((or (hvac:str-ipos "清理底图" p) (hvac:str-ipos "底图清理" p))
     (list "DTQL" "建筑底图一键清理与 Purge 瘦身" "批量清理(支持UNDO)" "删除无用建筑填充/标注/零长线并保护 H-* 暖通专业图层"))

    ((or (hvac:str-ipos "导入" p) (and (hvac:str-ipos "EXCEL" p) (hvac:str-ipos "更新" p)))
     (list "EXGX" "Excel 数据差异预览并批量更新至 CAD" "批量修改(预览确认)" "按句柄或设备编号自动对比差异，确认后回写 CAD 并支持 UNDO"))

    ((and (hvac:str-ipos "EXCEL" p) (or (hvac:str-ipos "表格" p) (hvac:str-ipos "导出" p)))
     (list "BGDC" "CAD 表格智能聚类导出为 Excel CSV" "导出文件(只读)" "自动识别行列关系导出 UTF-8 BOM CSV"))

    ((or (hvac:str-ipos "重复" p) (hvac:str-ipos "遗漏" p))
     (list "BHJC" "编号重复与遗漏自动检查" "只读检查/红圈" "自动按前缀检测重号与断号并输出检查表"))

    ((or (hvac:str-ipos "翻译" p) (hvac:str-ipos "英文" p))
     (list "WZFY" "暖通专业中英文离线批量翻译" "批量修改(支持UNDO)" "内置暖通工程专业词典，支持中译英、英译中与双语对照"))

    ((or (hvac:str-ipos "错别字" p) (hvac:str-ipos "错字" p) (hvac:str-ipos "废止规范" p))
     (list "WZCT" "设计说明错别字与废止国标规范检查" "诊断/可选修复" "检测暖通常见错字与废止国标号并可一键修复"))

    ((or (hvac:str-ipos "焓湿" p) (hvac:str-ipos "空气处理" p))
     (list "HXTU" "CAD 内直接绘制全矢量高精度焓湿图" "绘图生成" "支持国标 135 度 i-d 图与 ASHRAE 正交图及任意海拔"))

    ((or (hvac:str-ipos "节能" p) (hvac:str-ipos "回收期" p))
     (list "JNJS" "暖通节能、年节电量与投资回收期计算" "工程计算" "计算节电量、年省电费、减碳量及静态回收期"))

    ((or (hvac:str-ipos "换算" p) (hvac:str-ipos "冷吨" p) (hvac:str-ipos "CFM" p))
     (list "DWHS" "暖通工程全能单位换算器" "工程计算" "压力/流量/冷量功率/温度即时换算"))

    ((or (hvac:str-ipos "线长" p) (hvac:str-ipos "总长度" p) (hvac:str-ipos "管线长度" p))
     (list "XJCC" "分图层管线长度统计与导出 Excel" "只读统计/CSV" "统计框选线条与多段线长度并按图层汇总"))

    ((or (hvac:str-ipos "留洞" p) (hvac:str-ipos "孔洞" p))
     (list "FGLD" "风管/水管穿墙穿板预留孔洞与提资表" "绘图生成/CSV" "自动计算含保温余量留洞尺寸并生成提资表"))

    ((or (hvac:str-ipos "碰撞" p) (hvac:str-ipos "管综" p))
     (list "FGPZ" "机电管综平面交叉碰撞扫描" "只读检查/标圈" "检测风管与水管/桥架交叉点并生成碰撞核查表"))

    ((or (hvac:str-ipos "最不利环路" p) (hvac:str-ipos "风管计算书" p))
     (list "FGYL" "风管最不利环路详细阻力计算书" "工程计算/CSV" "输出沿程/局阻详细明细与推荐风机全压"))

    ((or (hvac:str-ipos "扬程" p) (hvac:str-ipos "水管计算书" p))
     (list "SGYL" "水系统最不利环路与水泵扬程计算书" "工程计算/CSV" "计算管道压降、设备压降与1.1安全系数水泵扬程"))

    ((or (hvac:str-ipos "方框删除" p) (hvac:str-ipos "框删" p))
     (list "FKSX" "方框内外图元批量裁剪删除" "批量清理(预览确认)" "按矩形框保留或删除全部图元，支持 UNDO"))

    ((or (hvac:str-ipos "倒字" p) (hvac:str-ipos "归正" p))
     (list "WZJX" "倒字与旋转文字一键归正" "批量修改(支持UNDO)" "消除镜像倒字并规范化文字角度"))

    ((or (hvac:str-ipos "防烟分区" p))
     (list "PYFQ" "GB 51251-2017 防烟分区面积与最长边核查" "只读核查/标圈" "按空间净高自动核查闭合防烟分区面积与长边限值"))

    ((or (hvac:str-ipos "提资" p))
     (list "GCTZ" "暖通向建筑/结构/电气三专业提资表" "生成表格/CSV" "一键输出机房面积/设备荷载/配电提资汇总单"))

    ((or (hvac:str-ipos "风管" p) (hvac:str-ipos "风速" p))
     (list "FLJS" "风管水力计算与 GB 50243 自动选型" "工程计算" "按风量与控制风速自动选截面、算阻力与钢板厚度"))

    ((or (hvac:str-ipos "水管" p) (hvac:str-ipos "管径" p))
     (list "SLJS" "空调/采暖水管水力计算与自动选 DN" "工程计算" "按负荷或流量计算流速、比摩阻并推荐保温厚度"))

    ((or (hvac:str-ipos "排烟" p) (hvac:str-ipos "防烟" p))
     (list "PYJS" "GB 51251-2017 机械排烟计算与强条校核" "工程计算" "计算排烟量、补风量、最小清晰高度与单口 Vmax"))

    (T nil)
  )
)

;; 命令 182: HVAI - GeekLab AI Agent 自然语言智能设计助手
(defun c:HVAI (/ dcl-id prompt plan res cmd fn-sym confirm)
  (hvac:init-defaults)
  (setq prompt nil plan nil res 0)
  (setq dcl-id (hvac:open-dialog "hvac_ai_agent"))
  (if dcl-id
    (progn
      (set_tile "ai_prompt" "帮我把当前图纸中所有设备按照从左到右、从上到下的顺序重新编号")
      (set_tile "ai_plan1"  "输入中文设计需求，点击[解析方案]先预览执行命令与影响范围，确认后再执行。")
      (set_tile "ai_plan2"  "所有批量修改操作均封装在 CAD UNDO 事务内，随时可按 U 一键撤销。")
      (action_tile "btn_parse"
        "(setq prompt (get_tile \"ai_prompt\") plan (hvac:ai-parse-intent prompt)) (if plan (progn (set_tile \"ai_plan1\" (strcat \"匹配命令: [\" (nth 0 plan) \"] \" (nth 1 plan) \" | 级别: \" (nth 2 plan))) (set_tile \"ai_plan2\" (nth 3 plan))) (progn (set_tile \"ai_plan1\" \"未匹配到明确命令，请补充关键词 (如: 重新编号/统计面积/底图对比/设备表一致/修改日期/批量PDF/审图)\") (set_tile \"ai_plan2\" \"您也可以在左侧常驻拖窗面板直接按分类或关键词检索全部 182 项命令。\")))")
      (action_tile "btn_run"
        "(setq prompt (get_tile \"ai_prompt\") plan (hvac:ai-parse-intent prompt)) (if plan (done_dialog 1) (set_tile \"ai_plan1\" \"请先输入可识别的自然语言指令!\"))")
      (action_tile "cancel" "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
    )
    ;; 无 DCL 时命令行回退
    (progn
      (princ "\n--- GeekLab 暖通社 AI 自然语言设计助手 (HVAI) ---")
      (princ "\n示例: 帮我统计所有办公室的面积生成Excel / 对比新旧两版建筑图纸 / 把所有图框设计日期改为今天")
      (setq prompt (getstring T "\n请输入您的设计指令: "))
      (if (and prompt (> (strlen prompt) 0))
        (progn
          (setq plan (hvac:ai-parse-intent prompt))
          (if plan
            (progn
              (princ (strcat "\n[AI 解析方案] 命令: " (nth 0 plan) " - " (nth 1 plan)))
              (princ (strcat "\n              风险级别: " (nth 2 plan) " | 说明: " (nth 3 plan)))
              (initget "Yes No")
              (setq confirm (getkword "\n确认执行该专业命令? [Yes/No] <Yes>: "))
              (if (or (null confirm) (= confirm "Yes")) (setq res 1))
            )
            (princ "\n[AI 助手] 未匹配到具体命令，请尝试包含关键词: 重新编号 / 统计面积 / 对比底图 / 一致性 / 图框日期 / PDF / 审图。")
          )
        )
      )
    )
  )
  (if (and (= res 1) plan)
    (progn
      (setq cmd (nth 0 plan)
            fn-sym (read (strcat "c:" cmd)))
      (princ (strcat "\n[GeekLab AI] 正在执行 -> [" cmd "] " (nth 1 plan) " ..."))
      (if (and fn-sym (eval fn-sym))
        (apply (eval fn-sym) nil)
        (princ (strcat "\n[GeekLab AI] 未找到命令函数 c:" cmd))
      )
    )
  )
  (princ)
)

(princ)
