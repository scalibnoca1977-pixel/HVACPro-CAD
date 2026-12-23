;;; ============================================================================
;;; HVACPro - 07_smoke.lsp
;;; 建筑防烟排烟专项计算与强条校核模块 (严格依据 GB 51251-2017 & 20K607)
;;; 命令: PYJS(机械排烟), JYJS(机械加压送风), ZRPY(自然排烟), FYSC(防排烟强条校核)
;;; 所有对话框回调均采用顶层命名函数，彻底杜绝跨平台嵌套 defun 作用域问题
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 34: PYJS - 机械排烟系统计算器 (GB 51251-2017 第4.5/4.6节 + 计算表/CSV导出)
;; ----------------------------------------------------------------------------

(defun hvac:pyjs-update (/ stype area h db gamma vent-cnt r q-des q-mk vmax q-each duct-sz ok-str)
  (setq stype    (nth (atoi (get_tile "py_type")) '("ROOM" "CORRIDOR" "GARAGE" "ATRIUM"))
        area     (max 10.0 (atof (get_tile "py_area")))
        h        (max 2.2 (atof (get_tile "py_h")))
        db       (max 0.5 (atof (get_tile "py_db")))
        gamma    (if (= (get_tile "py_wall") "1") 0.5 1.0)
        vent-cnt (max 1 (atoi (get_tile "py_ncnt"))))
  (setq r (hvac:calc-smoke-exhaust area h stype))
  (setq q-des (cdr (assoc "QDESIGN" r))
        q-mk  (cdr (assoc "QMAKEUP" r)))
  (setq vmax (hvac:calc-smoke-vmax gamma db 15.0))
  (setq q-each (/ q-des (float vent-cnt)))
  (setq duct-sz (hvac:auto-size-rect-duct q-des 15.0 0))
  (setq ok-str (if (<= q-each vmax) "满足(<=Vmax)" "超限!请增加排烟口或加厚储烟仓"))
  (setq *hvac-py-row*
    (list stype (hvac:num-str area 1) (hvac:num-str h 2)
          (hvac:num-str (cdr (assoc "HQ" r)) 2)
          (itoa (hvac:round q-des)) (itoa (hvac:round q-mk))
          (itoa vent-cnt) (itoa (hvac:round vmax))
          (strcat (itoa (car duct-sz)) "x" (itoa (cadr duct-sz)))))
  (set_tile "py_out1"
    (strcat "计算排烟量=" (itoa (hvac:round q-des)) " m3/h | 机械补风(>=50%)="
            (itoa (hvac:round q-mk)) " m3/h"))
  (set_tile "py_out2"
    (strcat "最小清晰高度 Hq=" (hvac:num-str (cdr (assoc "HQ" r)) 2)
            "m | 最小储烟仓=" (hvac:num-str (cdr (assoc "DBMIN" r)) 2)
            "m | 推荐主管 " (itoa (car duct-sz)) "x" (itoa (cadr duct-sz))))
  (set_tile "py_out3"
    (strcat "单口排烟=" (itoa (hvac:round q-each)) " | 最大允许 Vmax="
            (itoa (hvac:round vmax)) " m3/h -> " ok-str))
)

(defun c:PYJS (/ dcl-id res pt csv-p rows)
  (hvac:init-defaults)
  (setq *hvac-py-row* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_smoke"))
  (if dcl-id
    (progn
      (hvac:populate-list "py_type" '("一般公共/工业建筑房间" "疏散走道 / 回廊" "地下汽车库" "中庭空间"))
      (set_tile "py_type" "0")
      (set_tile "py_area" "450")
      (set_tile "py_h" "4.2")
      (set_tile "py_db" "1.0")
      (set_tile "py_ncnt" "2")
      (set_tile "py_wall" "0")
      (hvac:pyjs-update)
      (action_tile "py_type"  "(hvac:pyjs-update)")
      (action_tile "btn_calc" "(hvac:pyjs-update)")
      (action_tile "btn_tbl"  "(hvac:pyjs-update) (done_dialog 2)")
      (action_tile "btn_csv"  "(hvac:pyjs-update) (done_dialog 3)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if *hvac-py-row*
        (progn
          (setq rows (list *hvac-py-row*))
          (cond
            ((= res 2)
             (hvac:begin-cmd)
             (setq pt (getpoint "\n指定机械排烟计算表插入点: "))
             (if pt
               (hvac:draw-table pt "机械排烟系统计算表 (GB 51251-2017)"
                 '("场所类型" "面积m2" "净高m" "清晰高m" "排烟m3/h" "补风m3/h" "口数" "Vmax" "推荐风管")
                 '(18 16 14 16 20 20 12 18 22) rows "H-TABLE")
             )
             (hvac:end-cmd)
            )
            ((= res 3)
             (setq csv-p (getfiled "导出排烟计算书 CSV" "排烟计算书.csv" "csv" 1))
             (if (and csv-p (hvac:write-csv csv-p
                              '("场所类型" "防烟分区面积(m2)" "空间净高(m)" "最小清晰高度(m)"
                                "设计排烟量(m3/h)" "设计补风量(m3/h)" "排烟口数量" "单口最大允许Vmax(m3/h)" "推荐主管规格")
                              rows))
               (princ (strcat "\n[PYJS] 排烟计算书已导出: " csv-p))
             )
            )
          )
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 35: JYJS - 机械加压送风系统计算器 (GB 51251-2017 第3.4节 + 查表校核)
;; ----------------------------------------------------------------------------

(defun hvac:jyjs-update (/ mode bldg-h floors dw dh dpf r ldes shaft-a vent-a)
  (setq mode   (nth (atoi (get_tile "jy_mode")) '("STAIR_BOTH" "STAIR_ONLY" "VEST_BOTH" "VEST_ELEV"))
        bldg-h (max 3.0 (atof (get_tile "jy_h")))
        floors (max 1 (atoi (get_tile "jy_flr")))
        dw     (max 0.8 (atof (get_tile "jy_dw")))
        dh     (max 1.8 (atof (get_tile "jy_dh")))
        dpf    (max 1 (atoi (get_tile "jy_dpf"))))
  (setq r (hvac:calc-pressurization mode bldg-h floors dw dh dpf))
  (setq ldes (cdr (assoc "LDESIGN" r)))
  (setq shaft-a (/ (/ ldes 3600.0) 15.0))
  (setq vent-a  (/ (/ ldes 3600.0 3.0) 5.5))
  (setq *hvac-jy-row*
    (list mode (hvac:num-str bldg-h 1) (itoa floors)
          (itoa (hvac:round (cdr (assoc "L1" r))))
          (itoa (hvac:round (+ (cdr (assoc "L2" r)) (cdr (assoc "L3" r)))))
          (itoa (hvac:round (cdr (assoc "LTABLE" r))))
          (itoa (hvac:round ldes))
          (hvac:num-str shaft-a 2)))
  (set_tile "jy_out1"
    (strcat "门洞风量 L1=" (itoa (hvac:round (cdr (assoc "L1" r))))
            " + 漏风 L2/L3=" (itoa (hvac:round (+ (cdr (assoc "L2" r)) (cdr (assoc "L3" r)))))
            " = 计算值 " (itoa (hvac:round (cdr (assoc "LCALC" r)))) " m3/h"))
  (set_tile "jy_out2"
    (strcat "表3.4.2查表值=" (itoa (hvac:round (cdr (assoc "LTABLE" r))))
            " | 取大值=" (itoa (hvac:round (cdr (assoc "LSEL" r))))
            " | 设计风量(x1.2)=" (itoa (hvac:round ldes)) " m3/h"))
  (set_tile "jy_out3"
    (strcat "土建风井净面积>=" (hvac:num-str shaft-a 2) "m2(<=15m/s) | 单层送风口有效面积>="
            (hvac:num-str vent-a 2) "m2(<=7m/s)"))
)

(defun c:JYJS (/ dcl-id res pt csv-p rows)
  (hvac:init-defaults)
  (setq *hvac-jy-row* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_press"))
  (if dcl-id
    (progn
      (hvac:populate-list "jy_mode"
        '("防烟楼梯间 (前室亦送风, v=0.7m/s)"
          "仅防烟楼梯间送风 (独立单门前室不送风, v=1.0m/s)"
          "独立/合用前室 (楼梯间亦送风, v=0.7m/s)"
          "消防电梯前室 (v=1.0m/s)"))
      (set_tile "jy_mode" "0")
      (set_tile "jy_h" "48")
      (set_tile "jy_flr" "15")
      (set_tile "jy_dw" "1.6")
      (set_tile "jy_dh" "2.0")
      (set_tile "jy_dpf" "1")
      (hvac:jyjs-update)
      (action_tile "jy_mode"  "(hvac:jyjs-update)")
      (action_tile "btn_calc" "(hvac:jyjs-update)")
      (action_tile "btn_tbl"  "(hvac:jyjs-update) (done_dialog 2)")
      (action_tile "btn_csv"  "(hvac:jyjs-update) (done_dialog 3)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if *hvac-jy-row*
        (progn
          (setq rows (list *hvac-jy-row*))
          (cond
            ((= res 2)
             (hvac:begin-cmd)
             (setq pt (getpoint "\n指定机械加压送风计算表插入点: "))
             (if pt
               (hvac:draw-table pt "机械加压送风系统计算表 (GB 51251-2017)"
                 '("系统部位" "高度m" "层数" "L1(m3/h)" "漏风L2/L3" "表3.4.2" "设计风量x1.2" "风井m2")
                 '(22 14 12 20 20 18 24 16) rows "H-TABLE")
             )
             (hvac:end-cmd)
            )
            ((= res 3)
             (setq csv-p (getfiled "导出加压送风计算书 CSV" "加压送风计算书.csv" "csv" 1))
             (if (and csv-p (hvac:write-csv csv-p
                              '("系统部位" "负担高度(m)" "层数" "门洞风量L1(m3/h)"
                                "漏风量L2/L3(m3/h)" "规范查表值(m3/h)" "设计风量1.2倍(m3/h)" "最小土建风井净面积(m2)")
                              rows))
               (princ (strcat "\n[JYJS] 加压送风计算书已导出: " csv-p))
             )
            )
          )
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 36: ZRPY - 自然排烟有效开窗面积与储烟仓校核 (GB 51251-2017 第4.3节)
;; ----------------------------------------------------------------------------

(defun c:ZRPY (/ area h win-w win-h win-cnt open-ang req-ratio req-area eff-each eff-tot
                 hq db-min ok-str pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq area (cond ((getreal "\n房间/防烟分区地面面积(m2) <300>: ")) (300.0)))
  (setq h (cond ((getreal "\n房间空间净高 H(m) <4.0>: ")) (4.0)))
  (setq req-ratio (cond ((getreal "\n规范要求开窗面积比(%, 普通公共建筑2%/工业或高危5%) <2.0>: ")) (2.0)))
  (setq win-w (cond ((getreal "\n单扇排烟窗宽度(m) <1.2>: ")) (1.2)))
  (setq win-h (cond ((getreal "\n单扇排烟窗高度(m) <1.5>: ")) (1.5)))
  (setq open-ang (cond ((getreal "\n悬窗/平开窗开启角度(度, >=70度按全窗面积计) <45>: ")) (45.0)))
  (setq win-cnt (cond ((getint "\n排烟窗扇数 <6>: ")) (6)))
  (setq eff-each (if (>= open-ang 70.0)
                   (* win-w win-h)
                   (* win-w win-h (sin (hvac:deg2rad open-ang)))))
  (setq eff-tot (* eff-each (float win-cnt)))
  (setq req-area (max 2.0 (* area (/ req-ratio 100.0))))
  (setq hq (if (> h 3.0) (+ 1.6 (* 0.1 h)) 1.6))
  (setq db-min (max (* 0.2 h) 0.5))
  (setq ok-str (if (>= eff-tot req-area) "合格(满足规范)" "不合格!有效开窗面积不足"))
  (princ (strcat "\n[ZRPY] 要求有效面积>=" (hvac:num-str req-area 2) "m2 | 实配有效面积="
                 (hvac:num-str eff-tot 2) "m2 (" (itoa win-cnt) "扇x" (hvac:num-str eff-each 2)
                 "m2) -> " ok-str))
  (princ (strcat "\n       最小清晰高度 Hq=" (hvac:num-str hq 2)
                 "m | 自然排烟最小储烟仓厚度=" (hvac:num-str db-min 2) "m (窗应设在储烟仓内)"))
  (if (setq pt (getpoint "\n点选插入自然排烟校核表位置 [回车跳过]: "))
    (hvac:draw-table pt "自然排烟开窗面积校核表 (GB 51251-2017)"
      '("房间面积m2" "净高m" "储烟仓>=m" "要求面积m2" "单扇有效m2" "扇数" "实配总面积m2" "结论")
      '(18 14 18 18 18 12 22 24)
      (list (list (hvac:num-str area 1) (hvac:num-str h 2) (hvac:num-str db-min 2)
                  (hvac:num-str req-area 2) (hvac:num-str eff-each 2) (itoa win-cnt)
                  (hvac:num-str eff-tot 2) ok-str))
      "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 37: FYSC - 防排烟 30m 保护半径核查与强条自检表 (GB 51251-2017 & 20K607)
;; ----------------------------------------------------------------------------

(defun c:FYSC (/ mode pt lay rad p1 p2 dist chk-rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Radius Dist Checklist")
  (setq mode (getkword "\n防排烟审查 [绘30m保护半径核查圆(Radius)/测两点排烟距(Dist)/生成强条自检表(Checklist)] <Radius>: "))
  (if (null mode) (setq mode "Radius"))
  (setq lay (hvac:ensure-layer "H-AUDIT" 1 "DASHED" 30))
  (cond
    ((= mode "Radius")
     (setq rad (cond ((getreal "\n核查半径(mm, GB51251房间排烟口最远水平距离30000mm) <30000>: ")) (30000.0)))
     (while (setq pt (getpoint "\n点选排烟口中心绘制保护半径核查圆 [回车结束]: "))
       (setq pt (hvac:3d0 pt))
       (hvac:make-circle pt rad lay nil)
       (hvac:make-text (list (car pt) (+ (cadr pt) rad (* 0.5 (hvac:th))))
                       (strcat "R=" (hvac:num-str (/ rad 1000.0) 1) "m 排烟核查")
                       (hvac:th) 0.0 lay "C" nil)
     )
    )
    ((= mode "Dist")
     (setq p1 (getpoint "\n点选排烟口中心: "))
     (if p1 (setq p2 (getpoint p1 "\n点选防烟分区内最远点: ")))
     (if (and p1 p2)
       (progn
         (setq dist (/ (distance (hvac:2d p1) (hvac:2d p2)) 1000.0))
         (hvac:make-line p1 p2 lay nil)
         (hvac:make-text (hvac:midpt p1 p2)
                         (strcat "L=" (hvac:num-str dist 2) "m "
                                 (if (<= dist 30.0) "(<=30m OK)" "(>30m 超限!)"))
                         (hvac:th) (hvac:readable-ang (angle p1 p2)) lay "C" nil)
         (princ (strcat "\n[FYSC] 水平距离 = " (hvac:num-str dist 2) "m "
                        (if (<= dist 30.0) "满足 GB51251 <=30m 要求。" "超过 30m 规范限值!")))
       )
     )
    )
    ((= mode "Checklist")
     (setq pt (getpoint "\n指定防排烟强条自检表插入点: "))
     (if pt
       (progn
         (setq chk-rows
           '(
             ("1" "GB51251-3.3.6"  "加压风口风速<=7m/s, 金属风管<=20m/s, 土建井道<=15m/s" "校核")
             ("2" "GB51251-3.3.11" "机械加压送风系统楼梯间40~50Pa、前室25~30Pa余压控制" "校核")
             ("3" "GB51251-4.4.7"  "金属排烟风管风速<=20m/s, 非金属<=15m/s, 排烟口<=10m/s" "校核")
             ("4" "GB51251-4.4.12" "防烟分区任一点至最近排烟口水平距离<=30m, 距安全出口>=1.5m" "校核")
             ("5" "GB51251-4.4.10" "排烟风机入口总管及穿越防火分区处设280℃排烟防火阀" "校核")
             ("6" "GB51251-4.5.2"  "补风量不小于排烟量50%, 机械补风口风速<=10m/s, 人员密集<=5m/s" "校核")
             ("7" "GB51251-4.4.8"  "排烟管道耐火极限满足规范(竖井0.5h/吊顶0.5h/明敷1.0h/车库0.5h)" "校核")
             ("8" "GB50016-9.3.11" "空调通风风管穿越防火分区、机房隔墙、变形缝两侧设70℃防火阀" "校核")
           )
         )
         (hvac:draw-table pt "暖通防排烟及防火施工图强条自检表 (20K607)"
           '("序号" "规范条文" "审查要点与限值" "状态")
           '(12 28 115 16) chk-rows "H-TABLE")
         (princ "\n[FYSC] 防排烟施工图强条自检表已生成。")
       )
     )
    )
  )
  (hvac:end-cmd)
)

(princ)
