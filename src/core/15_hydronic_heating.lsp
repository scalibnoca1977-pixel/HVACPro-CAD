;;; ============================================================================
;;; HVACPro - 15_hydronic_heating.lsp
;;; 水力平衡、分集水器、冷却塔、多联机冷媒安全、板换、热膨胀、锅炉、冷库与冷凝水模块
;;; 命令(12个): SLPH, FSQ, LQT, LMCZ, BHRQ, GWRP, GLF, LKFH, ZXD, FLPH, DWJS, FGBZ2
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 98: SLPH - 多支路水系统水力平衡与平衡阀 Kv 值计算 (GB 50736 <=15%)
;; ----------------------------------------------------------------------------

(defun hvac:calc-hydronic-balance (q1 dp1 q2 dp2 q3 dp3 / dp-max dp-min unbal kv1 kv2 kv3)
  ;; 返回最大阻力、最小阻力、不平衡率(%) 与各支路平衡阀 Kv = G / sqrt(dP_bar)
  (setq dp-max (max (float dp1) (float dp2) (float dp3)))
  (setq dp-min (min (float dp1) (float dp2) (float dp3)))
  (setq unbal (if (> dp-max 0.01) (* 100.0 (/ (- dp-max dp-min) dp-max)) 0.0))
  ;; 需消耗剩余压头 (kPa), 最小取 3 kPa 阀门自身压降; 1 bar = 100 kPa
  (setq kv1 (/ (float q1) (sqrt (/ (max 3.0 (- dp-max (float dp1))) 100.0))))
  (setq kv2 (/ (float q2) (sqrt (/ (max 3.0 (- dp-max (float dp2))) 100.0))))
  (setq kv3 (/ (float q3) (sqrt (/ (max 3.0 (- dp-max (float dp3))) 100.0))))
  (list (cons "DPMAX" dp-max) (cons "DPMIN" dp-min) (cons "UNBAL" unbal)
        (cons "KV1" kv1) (cons "KV2" kv2) (cons "KV3" kv3))
)

(defun hvac:slph-update (/ q1 dp1 q2 dp2 q3 dp3 r)
  (setq q1  (max 0.1 (atof (get_tile "ph_q1")))  dp1 (max 1.0 (atof (get_tile "ph_dp1")))
        q2  (max 0.1 (atof (get_tile "ph_q2")))  dp2 (max 1.0 (atof (get_tile "ph_dp2")))
        q3  (max 0.1 (atof (get_tile "ph_q3")))  dp3 (max 1.0 (atof (get_tile "ph_dp3"))))
  (setq r (hvac:calc-hydronic-balance q1 dp1 q2 dp2 q3 dp3))
  (setq *hvac-ph-res* (list (cons "Q1" q1) (cons "DP1" dp1) (cons "Q2" q2) (cons "DP2" dp2)
                            (cons "Q3" q3) (cons "DP3" dp3) (cons "R" r)))
  (set_tile "ph_out1"
    (strcat "最不利阻力=" (hvac:num-str (cdr (assoc "DPMAX" r)) 1)
            "kPa | 最大不平衡率=" (hvac:num-str (cdr (assoc "UNBAL" r)) 1) "% "
            (if (<= (cdr (assoc "UNBAL" r)) 15.0) "[合格<=15%]" "[超15%!须设静态/动态平衡阀]")))
  (set_tile "ph_out2"
    (strcat "建议平衡阀Kv: 支路1=" (hvac:num-str (cdr (assoc "KV1" r)) 1)
            " | 支路2=" (hvac:num-str (cdr (assoc "KV2" r)) 1)
            " | 支路3=" (hvac:num-str (cdr (assoc "KV3" r)) 1) " (m3/h)"))
)

(defun c:SLPH (/ dcl-id res r pt rows csv-f)
  (hvac:init-defaults)
  (setq *hvac-ph-res* nil)
  (setq dcl-id (hvac:open-dialog "hvac_calc_balance"))
  (if dcl-id
    (progn
      (set_tile "ph_q1" "25.0") (set_tile "ph_dp1" "48.0")
      (set_tile "ph_q2" "20.0") (set_tile "ph_dp2" "34.0")
      (set_tile "ph_q3" "15.0") (set_tile "ph_dp3" "22.0")
      (hvac:slph-update)
      (action_tile "btn_calc" "(hvac:slph-update)")
      (action_tile "btn_tbl"  "(hvac:slph-update) (done_dialog 2)")
      (action_tile "btn_csv"  "(hvac:slph-update) (done_dialog 3)")
      (action_tile "cancel"   "(done_dialog 0)")
      (setq res (start_dialog))
      (unload_dialog dcl-id)
      (if *hvac-ph-res*
        (progn
          (setq r (cdr (assoc "R" *hvac-ph-res*)))
          (setq rows
            (list
              (list "支路1(不利)" (hvac:num-str (cdr (assoc "Q1" *hvac-ph-res*)) 1)
                    (hvac:num-str (cdr (assoc "DP1" *hvac-ph-res*)) 1)
                    (hvac:num-str (- (cdr (assoc "DPMAX" r)) (cdr (assoc "DP1" *hvac-ph-res*))) 1)
                    (hvac:num-str (cdr (assoc "KV1" r)) 1))
              (list "支路2" (hvac:num-str (cdr (assoc "Q2" *hvac-ph-res*)) 1)
                    (hvac:num-str (cdr (assoc "DP2" *hvac-ph-res*)) 1)
                    (hvac:num-str (- (cdr (assoc "DPMAX" r)) (cdr (assoc "DP2" *hvac-ph-res*))) 1)
                    (hvac:num-str (cdr (assoc "KV2" r)) 1))
              (list "支路3" (hvac:num-str (cdr (assoc "Q3" *hvac-ph-res*)) 1)
                    (hvac:num-str (cdr (assoc "DP3" *hvac-ph-res*)) 1)
                    (hvac:num-str (- (cdr (assoc "DPMAX" r)) (cdr (assoc "DP3" *hvac-ph-res*))) 1)
                    (hvac:num-str (cdr (assoc "KV3" r)) 1))
            )
          )
          (cond
            ((= res 2)
             (hvac:begin-cmd)
             (if (setq pt (getpoint "\n指定水力平衡计算表插入点: "))
               (hvac:draw-table pt (strcat "水系统多支路水力平衡表 (不平衡率 " (hvac:num-str (cdr (assoc "UNBAL" r)) 1) "%)")
                 '("并联支路" "流量m3/h" "阻力kPa" "富裕压头kPa" "平衡阀Kv")
                 '(22 18 18 22 20) rows "H-TABLE")
             )
             (hvac:end-cmd)
            )
            ((= res 3)
             (setq csv-f (getfiled "导出水力平衡表 (CSV)" "HVACPro_水力平衡表.csv" "csv" 1))
             (if csv-f (hvac:write-csv csv-f '("并联支路" "流量m3/h" "阻力kPa" "富裕压头kPa" "平衡阀Kv") rows))
            )
          )
        )
      )
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 99: FSQ - 空调/采暖分集水器筒体尺寸计算与国标详图绘制
;; ----------------------------------------------------------------------------

(defun c:FSQ (/ q-tot dn-max branches d-vel d-std len-mm pt sc x0 y0 w h i bx)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-tot    (cond ((getreal "\n分集水器总循环流量 G(m3/h) <120>: ")) (120.0)))
  (setq dn-max   (cond ((getint  "\n最大单根接管公称直径 DN(mm) <150>: ")) (150)))
  (setq branches (max 2 (cond ((getint "\n分路接管总数量(不含主进出) <4>: ")) (4))))
  ;; 筒内流速控制在 0.5~0.8 m/s 且 D >= (1.5~2.0) * DNmax
  (setq d-vel (* 1000.0 (sqrt (/ (* 4.0 (/ q-tot 3600.0)) (* *hvac-pi* 0.65)))))
  (setq d-std (hvac:next-std-size (max d-vel (* 1.8 (float dn-max))) '(200 250 300 350 400 450 500 600 700 800)))
  ;; 筒体长度 = 两端封头 + 各分支间距(约 350~450mm)
  (setq len-mm (+ 600 (* (+ branches 1) 420)))
  (princ (strcat "\n[FSQ 分集水器] 推荐筒体规格: DN" (itoa d-std) " x L=" (itoa len-mm)
                 "mm (配DN40自动排气阀、DN50排污阀、压力表与温度计套管)。"))
  (if (setq pt (getpoint "\n指定分集水器详图插入点: "))
    (progn
      (hvac:ensure-layer "H-EQUIP" 3 "Continuous" 35)
      (hvac:ensure-layer "H-PIPE-LDG" 4 "Continuous" 30)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq sc (/ (float *hvac-scale*) 100.0))
      (setq x0 (car pt) y0 (cadr pt) w (* (float len-mm) sc) h (* (float d-std) sc))
      ;; 绘制筒身与左右椭圆形封头
      (hvac:make-rect (list x0 y0) (list (+ x0 w) (+ y0 h)) "H-EQUIP" (* 25.0 sc)
        (list (cons "TYPE" "EQUIP") (cons "SPEC" (strcat "分集水器 DN" (itoa d-std) "x" (itoa len-mm)))))
      (hvac:make-arc (list x0 (+ y0 (* 0.5 h))) (* 0.5 h) (* 0.5 *hvac-pi*) (* 1.5 *hvac-pi*) "H-EQUIP" nil)
      (hvac:make-arc (list (+ x0 w) (+ y0 (* 0.5 h))) (* 0.5 h) (* 1.5 *hvac-pi*) (* 0.5 *hvac-pi*) "H-EQUIP" nil)
      ;; 顶部压力表/排气阀 + 底部排污阀
      (hvac:make-line (list (+ x0 (* 0.12 w)) (+ y0 h)) (list (+ x0 (* 0.12 w)) (+ y0 h (* 220.0 sc))) "H-PIPE-LDG" nil)
      (hvac:make-circle (list (+ x0 (* 0.12 w)) (+ y0 h (* 300.0 sc))) (* 80.0 sc) "H-ANNO" nil)
      (hvac:make-text (list (+ x0 (* 0.12 w)) (+ y0 h (* 300.0 sc))) "P" (* 90.0 sc) 0.0 "H-ANNO" "MC" nil)
      (hvac:make-line (list (+ x0 (* 0.88 w)) y0) (list (+ x0 (* 0.88 w)) (- y0 (* 260.0 sc))) "H-PIPE-LDG" nil)
      ;; 绘制各分支接管
      (setq i 1)
      (while (<= i branches)
        (setq bx (+ x0 (* (/ (float i) (float (1+ branches))) w)))
        (hvac:make-line (list bx (+ y0 h)) (list bx (+ y0 h (* 450.0 sc))) "H-PIPE-LDG" nil)
        (hvac:make-text (list (+ bx (* 40.0 sc)) (+ y0 h (* 280.0 sc))) (strcat "支" (itoa i)) (* 110.0 sc) 0.0 "H-ANNO" "L" nil)
        (setq i (1+ i))
      )
      (hvac:make-text (list (+ x0 (* 0.5 w)) (- y0 (* 360.0 sc)))
                      (strcat "分/集水器 DN" (itoa d-std) " L=" (itoa len-mm) "mm (Q=" (hvac:num-str q-tot 0) "m3/h)")
                      (* 1.0 (hvac:th)) 0.0 "H-ANNO" "C" nil)
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 100: LQT - 冷却塔流量、蒸发/飘水/排污补水量计算
;; ----------------------------------------------------------------------------

(defun c:LQT (/ q-cool cop q-rej dt q-circ w-evap w-drift w-blow w-tot pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-cool (cond ((getreal "\n冷水机组总制冷量 Qe(kW) <1000>: ")) (1000.0)))
  (setq cop    (cond ((getreal "\n冷机满负荷 COP (离心5.8/螺杆5.0) <5.5>: ")) (5.5)))
  (setq dt     (cond ((getreal "\n冷却水温差 dT(℃, 通常5℃即32/37℃) <5.0>: ")) (5.0)))
  ;; 排热量 Qrej = Qe * (1 + 1/COP) * 1.05
  (setq q-rej  (* q-cool (+ 1.0 (/ 1.0 (max 1.5 cop))) 1.05))
  (setq q-circ (hvac:load-to-flow q-rej dt))
  ;; 蒸发损失 ≈ 0.00153 * dT * G, 飘水 ≈ 0.0005 * G, 浓缩倍数 N=3 时排污 ≈ 0.5 * 蒸发
  (setq w-evap  (* 0.00153 dt q-circ)
        w-drift (* 0.0005 q-circ)
        w-blow  (* 0.5 w-evap)
        w-tot   (+ w-evap w-drift w-blow))
  (princ (strcat "\n[LQT 冷却塔计算] 排热量=" (hvac:num-str q-rej 1) "kW | 冷却水量=" (hvac:num-str q-circ 1)
                 "m3/h | 蒸发=" (hvac:num-str w-evap 2) " + 飘水=" (hvac:num-str w-drift 2)
                 " + 排污=" (hvac:num-str w-blow 2) " -> 总补水量=" (hvac:num-str w-tot 2)
                 "m3/h (占循环量 " (hvac:num-str (* 100.0 (/ w-tot (max 0.1 q-circ))) 2) "%)"))
  (if (setq pt (getpoint "\n指定冷却塔选型与补水表插入点 [回车跳过]: "))
    (progn
      (setq rows
        (list
          (list (hvac:num-str q-cool 0) (hvac:num-str q-rej 1) (hvac:num-str q-circ 1)
                (hvac:num-str w-evap 2) (hvac:num-str w-blow 2) (hvac:num-str w-tot 2))
        )
      )
      (hvac:draw-table pt "冷却塔循环水量与补水量计算表"
        '("冷量kW" "排热量kW" "冷却水量m3/h" "蒸发m3/h" "排污m3/h" "总补水m3/h")
        '(18 20 24 18 18 20) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 101: LMCZ - 多联机 (VRV/VRF) 制冷剂泄漏安全浓度校核 (GB 50736 / GB/T 9237)
;; ----------------------------------------------------------------------------

(defun hvac:calc-vrv-safety (ref-type charge-kg room-area room-h / lim vol conc min-vol ok)
  ;; GB/T 9237 / GB 50736: R410A 实用浓度限值 0.44 kg/m3 (设计院保守常按 0.30~0.44), R32 0.061 kg/m3, R134a 0.25 kg/m3
  (setq lim
    (cond
      ((= (strcase ref-type) "R32")   0.061)
      ((= (strcase ref-type) "R134A") 0.25)
      (T                              0.44) ;; R410A
    )
  )
  (setq vol (max 0.1 (* (float room-area) (float room-h))))
  (setq conc (/ (float charge-kg) vol))
  (setq min-vol (/ (float charge-kg) lim))
  (setq ok (<= conc lim))
  (list (cons "LIM" lim) (cons "VOL" vol) (cons "CONC" conc)
        (cons "MINVOL" min-vol) (cons "OK" (if ok 1 0)))
)

(defun c:LMCZ (/ ref chg area h r)
  (hvac:init-defaults)
  (initget "R410A R32 R134A")
  (setq ref (getkword "\n制冷剂类型 [R410A/R32/R134A] <R410A>: "))
  (if (null ref) (setq ref "R410A"))
  (setq chg  (cond ((getreal "\n该独立多联机系统总充注量(kg, 主机+液管追加) <18.5>: ")) (18.5)))
  (setq area (cond ((getreal "\n所服务的最小密闭房间面积(m2) <12.0>: ")) (12.0)))
  (setq h    (cond ((getreal "\n最小房间净高(m) <2.8>: ")) (2.8)))
  (setq r (hvac:calc-vrv-safety ref chg area h))
  (princ (strcat "\n[LMCZ 冷媒安全校核] " ref " 总充注量=" (hvac:num-str chg 2)
                 "kg | 最小房间容积=" (hvac:num-str (cdr (assoc "VOL" r)) 1)
                 "m3 | 泄漏浓度=" (hvac:num-str (cdr (assoc "CONC" r)) 3)
                 "kg/m3 (限值 " (hvac:num-str (cdr (assoc "LIM" r)) 3) "kg/m3) -> "
                 (if (= (cdr (assoc "OK" r)) 1)
                   "【合格】"
                   (strcat "【超标警报! 最小需房间容积 " (hvac:num-str (cdr (assoc "MINVOL" r)) 1)
                           "m3，须设制冷剂泄漏报警+事故排风或拆分系统!】"))))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 102: BHRQ - 板式换热器 LMTD 对数平均温差与换热面积选型
;; ----------------------------------------------------------------------------

(defun c:BHRQ (/ q-kw t1i t1o t2i t2o k-val dt1 dt2 lmtd area g1 g2 pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-kw  (cond ((getreal "\n设计换热量 Q(kW) <800>: ")) (800.0)))
  (setq t1i   (cond ((getreal "\n一次侧进水温度 t1'(℃) <85>: ")) (85.0)))
  (setq t1o   (cond ((getreal "\n一次侧出水温度 t1''(℃) <60>: ")) (60.0)))
  (setq t2i   (cond ((getreal "\n二次侧回水温度 t2'(℃) <40>: ")) (40.0)))
  (setq t2o   (cond ((getreal "\n二次侧供水温度 t2''(℃) <50>: ")) (50.0)))
  (setq k-val (cond ((getreal "\n板换传热系数 K(W/(m2·K), 水-水常取3500~4500) <3800>: ")) (3800.0)))
  ;; 逆流端差
  (setq dt1 (max 0.5 (abs (- t1i t2o)))
        dt2 (max 0.5 (abs (- t1o t2i))))
  (setq lmtd (if (< (abs (- dt1 dt2)) 0.1) dt1 (/ (- dt1 dt2) (log (/ dt1 dt2)))))
  ;; 含 1.15 污垢余量
  (setq area (* 1.15 (/ (* q-kw 1000.0) (* k-val lmtd))))
  (setq g1 (hvac:load-to-flow q-kw (abs (- t1i t1o)))
        g2 (hvac:load-to-flow q-kw (abs (- t2o t2i))))
  (princ (strcat "\n[BHRQ 板换计算] 逆流 LMTD=" (hvac:num-str lmtd 2)
                 "℃ | 换热面积(含15%余量)=" (hvac:num-str area 2)
                 "m2 | 一次侧水量=" (hvac:num-str g1 1) "m3/h | 二次侧水量=" (hvac:num-str g2 1) "m3/h"))
  (if (setq pt (getpoint "\n指定板式换热器选型表插入点 [回车跳过]: "))
    (progn
      (setq rows (list (list (hvac:num-str q-kw 0) (strcat (hvac:num-str t1i 0) "/" (hvac:num-str t1o 0))
                             (strcat (hvac:num-str t2i 0) "/" (hvac:num-str t2o 0))
                             (hvac:num-str lmtd 2) (hvac:num-str area 1)
                             (strcat (hvac:num-str g1 1) "/" (hvac:num-str g2 1)))))
      (hvac:draw-table pt "板式换热器工艺选型计算表"
        '("负荷kW" "一次侧℃" "二次侧℃" "LMTD℃" "面积m2" "一/二次流量m3/h")
        '(18 20 20 16 18 26) rows "H-TABLE")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 103: GWRP - 供热/热水管道热伸长量与补偿器核算
;; ----------------------------------------------------------------------------

(defun c:GWRP (/ mat alpha len-m t-inst t-work dl-mm comp-cnt)
  (hvac:init-defaults)
  (initget "Steel Copper PPR")
  (setq mat (getkword "\n管道材质 [碳钢管(Steel)/紫铜管(Copper)/PPR塑料管(PPR)] <Steel>: "))
  (setq alpha
    (cond
      ((= mat "Copper") 0.017)
      ((= mat "PPR")    0.150)
      (T                0.012) ;; 钢管 0.012 mm/(m·℃)
    )
  )
  (setq len-m  (cond ((getreal "\n直管段计算长度 L(m) <50>: ")) (50.0)))
  (setq t-inst (cond ((getreal "\n安装环境温度 t0(℃) <10>: ")) (10.0)))
  (setq t-work (cond ((getreal "\n最高运行介质温度 tmax(℃) <85>: ")) (85.0)))
  (setq dl-mm (* alpha len-m (abs (- t-work t-inst))))
  (setq comp-cnt (max 1 (hvac:ceil (/ dl-mm 60.0))))
  (princ (strcat "\n[GWRP 热膨胀计算] 线膨胀系数=" (hvac:num-str alpha 3)
                 "mm/(m·℃) | 温升=" (hvac:num-str (abs (- t-work t-inst)) 1)
                 "℃ -> 总热伸长量 dL=" (hvac:num-str dl-mm 1)
                 "mm (若单台轴向波纹补偿器补偿量60mm，至少需 " (itoa comp-cnt) " 组，固定支架间设导向支架)。"))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 104: GLF - 燃气锅炉房耗气量、烟囱直径与软化水箱核算
;; ----------------------------------------------------------------------------

(defun c:GLF (/ q-kw eff gas-m3h flue-m3h chimney-d soft-m3)
  (hvac:init-defaults)
  (setq q-kw (cond ((getreal "\n锅炉额定供热量 Q(kW, 1吨蒸汽≈700kW) <1400>: ")) (1400.0)))
  (setq eff  (cond ((getreal "\n锅炉热效率 (冷凝0.96 / 常规0.92) <0.93>: ")) (0.93)))
  ;; 天然气低位热值按 35.5 MJ/Nm3 (≈9.86 kWh/Nm3)
  (setq gas-m3h (/ q-kw (* 9.86 (max 0.5 eff))))
  ;; 烟气量约 12.5 Nm3/Nm3天然气 -> 排烟温度140℃工况放大1.51倍 -> 按烟速 8 m/s 选烟囱直径
  (setq flue-m3h (* gas-m3h 12.5 1.51))
  (setq chimney-d (hvac:next-std-size (* 1000.0 (sqrt (/ (* 4.0 (/ flue-m3h 3600.0)) (* *hvac-pi* 8.0))))
                                      '(200 250 300 350 400 450 500 600 700 800 1000)))
  ;; 软化水箱按系统小时补水量 (约循环水量的2%, 储备2小时)
  (setq soft-m3 (max 2.0 (* 0.04 (hvac:load-to-flow q-kw 25.0))))
  (princ (strcat "\n[GLF 锅炉房核算] 天然气耗量=" (hvac:num-str gas-m3h 1)
                 " Nm3/h | 排烟量=" (itoa (hvac:round flue-m3h))
                 " m3/h -> 推荐不锈钢烟囱 DN" (itoa chimney-d)
                 " | 软化水箱有效容积>=" (hvac:num-str soft-m3 1) " m3。"))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 105: LKFH - 冷库/低温冷藏间冷负荷快速估算
;; ----------------------------------------------------------------------------

(defun c:LKFH (/ ktype area h vol idx q-kw)
  (hvac:init-defaults)
  (initget "High Mid Low")
  (setq ktype (getkword "\n冷库类型 [高温保鲜0~5℃(High)/中温冷藏-18℃(Mid)/低温速冻-28℃(Low)] <Mid>: "))
  (setq area (cond ((getreal "\n冷库地面面积(m2) <100>: ")) (100.0)))
  (setq h    (cond ((getreal "\n冷库净高(m) <4.5>: ")) (4.5)))
  (setq vol (* area h))
  ;; 实用估算指标 (W/m3 容积冷负荷, 含围护/货物/开门渗透/融霜)
  (setq idx (cond ((= ktype "High") 45.0) ((= ktype "Low") 110.0) (T 68.0)))
  (setq q-kw (/ (* vol idx) 1000.0))
  (princ (strcat "\n[LKFH 冷库负荷] 容积=" (hvac:num-str vol 1)
                 "m3 | 指标=" (hvac:num-str idx 0) "W/m3 -> 估算冷负荷="
                 (hvac:num-str q-kw 2) " kW (选配冷风机与制冷机组建议乘1.15安全系数="
                 (hvac:num-str (* 1.15 q-kw) 2) " kW)。"))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 106: ZXD - 水泵/风机/冷机减振器选型与隔振效率计算
;; ----------------------------------------------------------------------------

(defun c:ZXD (/ wt rpm n-pts w-pt f-exc f-nat ratio trans eff)
  (hvac:init-defaults)
  (setq wt    (cond ((getreal "\n设备运行总重量(kg, 含基础及水重) <1200>: ")) (1200.0)))
  (setq rpm   (cond ((getreal "\n设备最低扰动转速(r/min, 水泵1450或2900/风机960) <1450>: ")) (1450.0)))
  (setq n-pts (max 4 (cond ((getint "\n减振支承点数(通常4/6/8个) <4>: ")) (4))))
  (setq w-pt  (/ (* 1.15 wt) (float n-pts)))
  (setq f-exc (/ rpm 60.0))
  ;; 要求频率比 f/f0 >= 3.0~4.0 -> 选弹簧减振器固有频率 f0 = 3.5Hz (静变形约 20mm)
  (setq f-nat (if (< rpm 1000.0) 3.0 4.0))
  (setq ratio (/ f-exc f-nat))
  (setq trans (/ 1.0 (max 1.1 (- (* ratio ratio) 1.0))))
  (setq eff   (* 100.0 (- 1.0 trans)))
  (princ (strcat "\n[ZXD 减振器选型] 单点荷载=" (hvac:num-str w-pt 1)
                 "kg | 扰动频率=" (hvac:num-str f-exc 1)
                 "Hz | 建议弹簧减振器固有频率<=" (hvac:num-str f-nat 1)
                 "Hz (静变形>=" (hvac:num-str (/ 250.0 (* f-nat f-nat)) 1)
                 "mm) | 频率比=" (hvac:num-str ratio 1) " | 隔振效率=" (hvac:num-str eff 1) "%。"))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 107: FLPH - 风管多支路阻力平衡计算与调节阀校核
;; ----------------------------------------------------------------------------

(defun c:FLPH (/ dp1 dp2 unbal d-add)
  (hvac:init-defaults)
  (setq dp1 (cond ((getreal "\n主干/最不利支路阻力 dP1(Pa) <240>: ")) (240.0)))
  (setq dp2 (cond ((getreal "\n并联近端支路阻力 dP2(Pa) <165>: ")) (165.0)))
  (setq unbal (* 100.0 (/ (abs (- dp1 dp2)) (max 1.0 (max dp1 dp2)))))
  (setq d-add (abs (- dp1 dp2)))
  (princ (strcat "\n[FLPH 风管平衡] 阻力差=" (hvac:num-str d-add 1)
                 "Pa | 不平衡率=" (hvac:num-str unbal 1) "% -> "
                 (if (<= unbal 15.0)
                   "【符合 GB 50736 <=15% 要求】"
                   "【超过15%! 建议缩小近端支管截面或设手动对开多叶调节阀(VCD)消耗多余压头】")))
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 108: DWJS - 空调冷凝水管管径自动选型 (GB 50736-2012 表8.5.12)
;; ----------------------------------------------------------------------------

(defun hvac:condensate-dn (cool-kw / q)
  ;; 依据 GB 50736-2012 表8.5.12 (负荷 kW -> 冷凝水干管最小 DN)
  (setq q (float cool-kw))
  (cond
    ((<= q 7.0)   20)
    ((<= q 17.6)  25)
    ((<= q 100.0) 32)
    ((<= q 176.0) 40)
    ((<= q 598.0) 50)
    ((<= q 1055.0) 80)
    ((<= q 1512.0) 100)
    ((<= q 12462.0) 125)
    (T             150)
  )
)

(defun c:DWJS (/ q-kw dn w-cond pt)
  (hvac:init-defaults)
  (setq q-kw (cond ((getreal "\n该段冷凝水管承担的空调总冷量 Q(kW) <45>: ")) (45.0)))
  (setq dn (hvac:condensate-dn q-kw))
  ;; 每 kW 制冷量约产冷凝水 0.4~0.8 kg/h (潮湿地区取 0.7 kg/h·kW)
  (setq w-cond (* 0.7 q-kw))
  (princ (strcat "\n[DWJS 冷凝水管] 承担冷量=" (hvac:num-str q-kw 1)
                 "kW (约产水 " (hvac:num-str w-cond 1) "kg/h) -> GB 50736 推荐管径 DN"
                 (itoa dn) " (水平干管坡度>=0.008, 支管>=0.01, 须保温防结露)。"))
  (if (setq pt (getpoint "\n点选标注冷凝水管规格 [回车跳过]: "))
    (progn
      (hvac:begin-cmd)
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (hvac:make-text pt (strcat "LN-DN" (itoa dn) " i=0.01") (* 0.85 (hvac:th)) 0.0 "H-ANNO" "L" nil)
      (hvac:end-cmd)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 命令 109: FGBZ2 - 双线风管平行外壁自动配对求中心线提取 (配合BIM翻模与提资!)
;; ----------------------------------------------------------------------------

(defun hvac:ang-parallel-p (a1 a2 / da)
  (setq da (abs (- (hvac:norm-ang a1) (hvac:norm-ang a2))))
  (if (> da *hvac-pi*) (setq da (- (* 2.0 *hvac-pi*) da)))
  (or (< da 0.05) (< (abs (- da *hvac-pi*)) 0.05))
)

(defun c:FGBZ2 (/ ss lines i j n ent ed etype p1 p2 q1 q2 a1 a2 used
                  len1 len2 d-perp mid1 mid2 c1 c2 cnt-pair cnt-poly)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选双线风管外壁 (LINE 自动配对求中心线) 或单线多段线 (LWPOLYLINE): ")
  (setq ss (ssget '((0 . "LINE,LWPOLYLINE"))))
  (setq cnt-pair 0 cnt-poly 0)
  (if ss
    (progn
      (hvac:ensure-layer "H-DUCT-CEN" 9 "CENTER" 13)
      (setq lines nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) etype (cdr (assoc 0 ed)))
        (cond
          ((= etype "LINE")
           (setq p1 (hvac:3d0 (cdr (assoc 10 ed))) p2 (hvac:3d0 (cdr (assoc 11 ed))))
           (if (> (distance p1 p2) 80.0)
             (setq lines (cons (list p1 p2 (angle p1 p2) (distance p1 p2)) lines))
           )
          )
          ((= etype "LWPOLYLINE")
           (hvac:make-lwpoly (hvac:lwpoly-verts ent) (hvac:lwpoly-closed-p ent) "H-DUCT-CEN" 0.0 nil)
           (setq cnt-poly (1+ cnt-poly))
          )
        )
        (setq i (1+ i))
      )
      ;; 对平行双线风管外壁自动配对 (夹角<3度、垂直间距100~3200mm、长度相近) 并提取精确中线
      (setq lines (reverse lines) n (length lines) used nil i 0)
      (while (< i n)
        (if (not (member i used))
          (progn
            (setq p1 (nth 0 (nth i lines)) p2 (nth 1 (nth i lines))
                  a1 (nth 2 (nth i lines)) len1 (nth 3 (nth i lines)))
            (setq mid1 (hvac:midpt p1 p2))
            (setq j (1+ i))
            (while (< j n)
              (if (and (not (member i used)) (not (member j used)))
                (progn
                  (setq q1 (nth 0 (nth j lines)) q2 (nth 1 (nth j lines))
                        a2 (nth 2 (nth j lines)) len2 (nth 3 (nth j lines)))
                  (if (and (hvac:ang-parallel-p a1 a2)
                           (< (abs (- len1 len2)) (* 0.35 (max len1 len2))))
                    (progn
                      (setq mid2 (hvac:midpt q1 q2))
                      (setq d-perp (hvac:pt-seg-dist mid1 q1 q2))
                      (if (and (>= d-perp 100.0) (<= d-perp 3200.0)
                               (<= (distance mid1 mid2) (+ d-perp (* 0.35 (max len1 len2)))))
                        (progn
                          ;; 对齐端点方向求两端中点连线
                          (if (< (distance p1 q1) (distance p1 q2))
                            (setq c1 (hvac:midpt p1 q1) c2 (hvac:midpt p2 q2))
                            (setq c1 (hvac:midpt p1 q2) c2 (hvac:midpt p2 q1))
                          )
                          (hvac:make-line c1 c2 "H-DUCT-CEN"
                            (list '("TYPE" . "DUCT_CEN") (cons "W" (itoa (hvac:round d-perp)))))
                          (setq used (cons i (cons j used)) cnt-pair (1+ cnt-pair))
                        )
                      )
                    )
                  )
                )
              )
              (setq j (1+ j))
            )
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[FGBZ2] 提取完成: 配对双线风管中线 " (itoa cnt-pair)
                     " 段 + 复制多段线中心线 " (itoa cnt-poly) " 条 (图层 H-DUCT-CEN)。"))
    )
  )
  (hvac:end-cmd)
)

(princ)
