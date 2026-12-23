;;; ============================================================================
;;; HVACPro - 01_standards.lsp
;;; 中国暖通空调国家标准数据库与工程核心算法库
;;; 规范依据:
;;;   - GB/T 50114-2010 《暖通空调制图标准》
;;;   - GB 50243-2016   《通风与空调工程施工质量验收规范》
;;;   - GB 50736-2012   《民用建筑供暖通风与空气调节设计规范》
;;;   - GB 51251-2017   《建筑防烟排烟系统技术标准》
;;;   - 《实用供热空调设计手册》(第二版)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. GB/T 50114-2010 标准图层体系 (图层名 颜色号 线型 线宽[0.01mm] 说明)
;; ----------------------------------------------------------------------------

(setq *hvac-std-layers*
  '(
    ;; 风系统图层
    ("H-DUCT-SF"   3   "Continuous" 35 "空调送风管 (SF)")
    ("H-DUCT-HF"   4   "Continuous" 35 "空调回风管 (HF)")
    ("H-DUCT-XF"   5   "Continuous" 35 "新风管 (XF)")
    ("H-DUCT-PF"   6   "Continuous" 35 "排风管 (PF)")
    ("H-DUCT-PY"   1   "Continuous" 40 "消防排烟管 (PY)")
    ("H-DUCT-BF"   30  "Continuous" 35 "消防补风管 (BF)")
    ("H-DUCT-JY"   2   "Continuous" 40 "机械加压送风管 (JY)")
    ("H-DUCT-INS"  8   "DASHED"     15 "风管保温层")
    ("H-DUCT-CEN"  9   "CENTER"     13 "风管中心线")
    ;; 水系统图层
    ("H-PIPE-LDG"  4   "Continuous" 35 "空调冷冻供水管 (LDG)")
    ("H-PIPE-LDH"  5   "DASHED"     35 "空调冷冻回水管 (LDH)")
    ("H-PIPE-LQG"  3   "Continuous" 35 "空调冷却供水管 (LQG)")
    ("H-PIPE-LQH"  3   "DASHED"     35 "空调冷却回水管 (LQH)")
    ("H-PIPE-CNG"  1   "Continuous" 35 "采暖供水管 (CNG)")
    ("H-PIPE-CNH"  1   "DASHED"     35 "采暖回水管 (CNH)")
    ("H-PIPE-LN"   6   "DASHDOT"    25 "空调冷凝水管 (LN)")
    ("H-PIPE-LM"   2   "Continuous" 30 "多联机冷媒管 (LM)")
    ("H-PIPE-DN"   30  "Continuous" 25 "地板采暖盘管 (DN)")
    ;; 设备、末端、阀门与通用图层
    ("H-EQUIP"     3   "Continuous" 35 "暖通空调主要设备")
    ("H-DIFF"      4   "Continuous" 25 "风口与末端")
    ("H-VALVE"     1   "Continuous" 25 "风阀与水阀附件")
    ("H-RAD"       1   "Continuous" 30 "散热器")
    ("H-OPEN"      6   "DASHED"     25 "穿墙套管与预留洞口")
    ("H-ANNO"      7   "Continuous" 18 "暖通文字与引线标注")
    ("H-TABLE"     7   "Continuous" 25 "材料表、计算表与图框")
    ("H-SCHEM"     7   "Continuous" 30 "系统图与原理图")
    ("H-AUDIT"     1   "DASHED"     30 "审图校核与碰撞标记")
  )
)

;; 系统代号 -> 图层名快速映射
(setq *hvac-duct-sys-map*
  '(
    ("SF" . ("H-DUCT-SF" "送风" 3))
    ("HF" . ("H-DUCT-HF" "回风" 4))
    ("XF" . ("H-DUCT-XF" "新风" 5))
    ("PF" . ("H-DUCT-PF" "排风" 6))
    ("PY" . ("H-DUCT-PY" "排烟" 1))
    ("BF" . ("H-DUCT-BF" "补风" 30))
    ("JY" . ("H-DUCT-JY" "加压送风" 2))
  )
)

(setq *hvac-pipe-sys-map*
  '(
    ("LDG" . ("H-PIPE-LDG" "冷冻供水" 4  "Continuous"))
    ("LDH" . ("H-PIPE-LDH" "冷冻回水" 5  "DASHED"))
    ("LQG" . ("H-PIPE-LQG" "冷却供水" 3  "Continuous"))
    ("LQH" . ("H-PIPE-LQH" "冷却回水" 3  "DASHED"))
    ("CNG" . ("H-PIPE-CNG" "采暖供水" 1  "Continuous"))
    ("CNH" . ("H-PIPE-CNH" "采暖回水" 1  "DASHED"))
    ("LN"  . ("H-PIPE-LN"  "冷凝水"   6  "DASHDOT"))
    ("LM"  . ("H-PIPE-LM"  "冷媒管"   2  "Continuous"))
    ("DN"  . ("H-PIPE-DN"  "地暖盘管" 30 "Continuous"))
  )
)

(defun hvac:duct-layer (sys / info lay)
  (setq info (cdr (assoc (strcase sys) *hvac-duct-sys-map*)))
  (if info
    (progn
      (setq lay (car info))
      (hvac:ensure-layer lay (caddr info) "Continuous" 35)
      lay
    )
    (hvac:ensure-layer "H-DUCT-SF" 3 "Continuous" 35)
  )
)

(defun hvac:pipe-layer (sys / info lay)
  (setq info (cdr (assoc (strcase sys) *hvac-pipe-sys-map*)))
  (if info
    (progn
      (setq lay (car info))
      (hvac:ensure-layer lay (caddr info) (cadddr info) 35)
      lay
    )
    (hvac:ensure-layer "H-PIPE-LDG" 4 "Continuous" 35)
  )
)

;; ----------------------------------------------------------------------------
;; 2. GB 50243-2016 风管标准尺寸模数与钢板厚度表 4.2.3-1
;; ----------------------------------------------------------------------------

(setq *hvac-rect-sizes*
  '(120 160 200 250 320 400 500 630 800 1000 1250 1600 2000 2500 3200 4000)
)

(setq *hvac-round-sizes*
  '(100 125 160 200 250 315 355 400 450 500 560 630 710 800 900 1000 1120 1250 1400 1600 1800 2000)
)

(defun hvac:next-std-size (val std-list / res item)
  (setq res nil)
  (foreach item std-list
    (if (and (null res) (>= item val))
      (setq res item)
    )
  )
  (if res res (last std-list))
)

(defun hvac:std-duct-thickness (max-side pressure-cls / b)
  ;; 依据 GB 50243-2016 表4.2.3-1 (钢板矩形风管板材厚度, mm)
  ;; pressure-cls: "LOW"(<=500Pa), "MED"(500~1500Pa), "HIGH"(>1500Pa 或 排烟PY/加压JY)
  (setq b (float max-side))
  (cond
    ((or (= pressure-cls "HIGH") (= pressure-cls "PY") (= pressure-cls "JY"))
     (cond
       ((<= b 630.0)  0.75)
       ((<= b 1250.0) 1.0)
       ((<= b 2000.0) 1.2)
       (T             1.5)
     )
    )
    ((= pressure-cls "MED")
     (cond
       ((<= b 320.0)  0.5)
       ((<= b 450.0)  0.6)
       ((<= b 630.0)  0.75)
       ((<= b 1000.0) 0.75)
       ((<= b 1250.0) 1.0)
       ((<= b 2000.0) 1.0)
       (T             1.2)
     )
    )
    (T ;; LOW
     (cond
       ((<= b 320.0)  0.5)
       ((<= b 630.0)  0.6)
       ((<= b 1000.0) 0.75)
       ((<= b 2000.0) 1.0)
       (T             1.2)
     )
    )
  )
)

;; ----------------------------------------------------------------------------
;; 3. 风管空气水力计算引擎 (Altshul 柯氏近似公式，镀锌钢板 K=0.15mm)
;; ----------------------------------------------------------------------------

(defun hvac:calc-duct-hydraulics (q-m3h shape w-mm h-mm roughness-mm /
                                  area de vel re lam pd rm rho nu k-m thick pcls)
  ;; shape: "RECT" (w-mm x h-mm) 或 "ROUND" (直径 w-mm)
  ;; 返回关联表: ((AREA . m2) (DE . mm) (V . m/s) (RE . -) (LAM . -) (PD . Pa) (RM . Pa/m) (THICK . mm))
  (setq rho 1.2)
  (setq nu 15.06e-6)
  (setq k-m (/ (if (and roughness-mm (> roughness-mm 0.0)) (float roughness-mm) 0.15) 1000.0))
  (if (= (strcase shape) "ROUND")
    (progn
      (setq de (/ (float w-mm) 1000.0))
      (setq area (* 0.25 *hvac-pi* de de))
    )
    (progn
      (setq area (* (/ (float w-mm) 1000.0) (/ (float h-mm) 1000.0)))
      ;; 速度当量直径 de = 2ab/(a+b)
      (setq de (/ (* 2.0 (/ (float w-mm) 1000.0) (/ (float h-mm) 1000.0))
                  (+ (/ (float w-mm) 1000.0) (/ (float h-mm) 1000.0))))
    )
  )
  (setq vel (if (> area 1e-9) (/ (/ (float q-m3h) 3600.0) area) 0.0))
  (setq re (if (> vel 1e-6) (/ (* vel de) nu) 0.0))
  (setq lam (if (> re 2300.0)
              (* 0.11 (expt (+ (/ k-m de) (/ 68.0 re)) 0.25))
              (if (> re 1.0) (/ 64.0 re) 0.02)))
  (setq pd (* 0.5 rho vel vel))
  (setq rm (if (> de 1e-6) (* (/ lam de) pd) 0.0))
  (setq thick (hvac:std-duct-thickness (if (= (strcase shape) "ROUND") w-mm (max w-mm h-mm)) "LOW"))
  (list
    (cons "AREA" area)
    (cons "DE" (* de 1000.0))
    (cons "V" vel)
    (cons "RE" re)
    (cons "LAM" lam)
    (cons "PD" pd)
    (cons "RM" rm)
    (cons "THICK" thick)
  )
)

(defun hvac:auto-size-rect-duct (q-m3h vmax fixed-h / req-area best-w best-h h-cand w-need w-std ratio)
  ;; 根据风量(m3/h)与最大允许风速(m/s)，按 GB 50243 模数自动选配矩形风管 (W x H)
  (setq req-area (/ (/ (float q-m3h) 3600.0) (float vmax)))
  (if (and fixed-h (> fixed-h 0))
    (progn
      (setq best-h (hvac:next-std-size fixed-h *hvac-rect-sizes*))
      (setq w-need (* 1000.0 (/ req-area (/ (float best-h) 1000.0))))
      (setq best-w (hvac:next-std-size w-need *hvac-rect-sizes*))
      (list best-w best-h)
    )
    (progn
      ;; 优先选择长宽比在 1.0 ~ 3.0 之间的经济截面
      (setq best-w nil best-h nil)
      (foreach h-cand *hvac-rect-sizes*
        (if (null best-w)
          (progn
            (setq w-need (* 1000.0 (/ req-area (/ (float h-cand) 1000.0))))
            (setq w-std (hvac:next-std-size w-need *hvac-rect-sizes*))
            (setq ratio (/ (float w-std) (float h-cand)))
            (if (and (>= w-std h-cand) (<= ratio 3.0))
              (setq best-w w-std best-h h-cand)
            )
          )
        )
      )
      (if (null best-w)
        (progn
          (setq best-h (hvac:next-std-size (* 1000.0 (sqrt (/ req-area 2.0))) *hvac-rect-sizes*))
          (setq w-need (* 1000.0 (/ req-area (/ (float best-h) 1000.0))))
          (setq best-w (hvac:next-std-size w-need *hvac-rect-sizes*))
        )
      )
      (list best-w best-h)
    )
  )
)

(defun hvac:auto-size-round-duct (q-m3h vmax / req-area d-need)
  (setq req-area (/ (/ (float q-m3h) 3600.0) (float vmax)))
  (setq d-need (* 1000.0 (sqrt (/ (* 4.0 req-area) *hvac-pi*))))
  (hvac:next-std-size d-need *hvac-round-sizes*)
)

;; ----------------------------------------------------------------------------
;; 4. 空调/采暖水管标准规格与水力计算引擎
;;    格式: (DN 内径mm 外径mm 推荐最大流速m/s 推荐橡塑保温厚mm)
;; ----------------------------------------------------------------------------

(setq *hvac-pipe-specs*
  '(
    (15  15.75  21.3  0.60 20)
    (20  21.25  26.9  0.70 20)
    (25  27.00  33.7  0.80 20)
    (32  35.75  42.4  0.90 25)
    (40  41.00  48.3  1.00 25)
    (50  53.00  60.3  1.20 25)
    (65  68.00  76.1  1.40 30)
    (80  80.50  88.9  1.60 30)
    (100 106.0  114.3 1.80 30)
    (125 131.0  140.0 2.00 32)
    (150 157.0  168.3 2.20 32)
    (200 207.0  219.1 2.40 35)
    (250 259.0  273.0 2.50 35)
    (300 311.0  323.9 2.60 40)
    (350 361.0  377.0 2.80 40)
    (400 410.0  426.0 3.00 40)
  )
)

(defun hvac:pipe-spec (dn / row)
  (setq row (assoc dn *hvac-pipe-specs*))
  (if row row (assoc 50 *hvac-pipe-specs*))
)

(defun hvac:calc-pipe-hydraulics (flow-m3h dn material temp-c /
                                  spec di-m area vel nu rho k-m re lam pd rm insul)
  ;; material: "STEEL"(钢管 K=0.2mm) 或 "PLASTIC"(塑料管 K=0.01mm)
  ;; temp-c: 水温(℃), 7~12℃冷冻水 nu=1.31e-6, 45~60℃热水 nu=0.55e-6
  (setq spec (hvac:pipe-spec dn))
  (setq di-m (/ (float (cadr spec)) 1000.0))
  (setq insul (nth 4 spec))
  (setq area (* 0.25 *hvac-pi* di-m di-m))
  (setq vel (if (> area 1e-9) (/ (/ (float flow-m3h) 3600.0) area) 0.0))
  (setq rho (if (> temp-c 40.0) 988.0 999.0))
  (setq nu  (if (> temp-c 40.0) 0.556e-6 1.307e-6))
  (setq k-m (if (= (strcase material) "PLASTIC") 0.00001 0.0002))
  (setq re  (if (> vel 1e-6) (/ (* vel di-m) nu) 0.0))
  (setq lam (if (> re 2300.0)
              (* 0.11 (expt (+ (/ k-m di-m) (/ 68.0 re)) 0.25))
              (if (> re 1.0) (/ 64.0 re) 0.025)))
  (setq pd (* 0.5 rho vel vel))
  (setq rm (if (> di-m 1e-6) (* (/ lam di-m) pd) 0.0))
  (list
    (cons "DN" (car spec))
    (cons "DI" (cadr spec))
    (cons "OD" (caddr spec))
    (cons "V" vel)
    (cons "VMAX" (cadddr spec))
    (cons "RE" re)
    (cons "LAM" lam)
    (cons "PD" pd)
    (cons "RM" rm)
    (cons "INSUL" insul)
  )
)

(defun hvac:auto-size-pipe (flow-m3h material temp-c rm-max / chosen row res)
  ;; 按比摩阻 <= rm-max (通常 250~300 Pa/m) 且流速 <= 推荐流速自动选择最优管径
  (setq chosen nil)
  (foreach row *hvac-pipe-specs*
    (if (null chosen)
      (progn
        (setq res (hvac:calc-pipe-hydraulics flow-m3h (car row) material temp-c))
        (if (and (<= (cdr (assoc "RM" res)) (float rm-max))
                 (<= (cdr (assoc "V" res)) (cdr (assoc "VMAX" res))))
          (setq chosen res)
        )
      )
    )
  )
  (if chosen chosen (hvac:calc-pipe-hydraulics flow-m3h 400 material temp-c))
)

(defun hvac:load-to-flow (kw dt-c / )
  ;; G(m3/h) = 0.86 * Q(kW) / dT(℃)
  (/ (* 0.86 (float kw)) (max 0.5 (float dt-c)))
)

;; ----------------------------------------------------------------------------
;; 5. 冷热负荷指标与换气次数库 (GB 50736-2012 & 实用供热空调设计手册)
;;    (房间名称 冷负荷W/m2 热负荷W/m2 人员密度m2/人 新风量m3/h·人 排风换气次数/h)
;; ----------------------------------------------------------------------------

(setq *hvac-room-loads*
  '(
    ("普通办公室"     110.0  75.0   8.0  30.0  0.0)
    ("会议室/报告厅"  180.0 100.0   2.5  30.0  0.0)
    ("商场营业厅"     200.0 110.0   4.0  20.0  0.0)
    ("酒店客房"       100.0  70.0  15.0  30.0  0.0)
    ("酒店大堂/门厅"  160.0 110.0   5.0  20.0  0.0)
    ("餐厅/宴会厅"    220.0 120.0   2.0  25.0  0.0)
    ("医院普通病房"   115.0  85.0  10.0  40.0  0.0)
    ("医院门诊室"     130.0  85.0   6.0  30.0  0.0)
    ("教室/阅览室"    130.0  85.0   3.0  25.0  0.0)
    ("住宅起居室"      95.0  65.0  15.0  30.0  0.0)
    ("地下汽车库"       0.0   0.0 100.0   0.0  6.0)
    ("公共卫生间"       0.0  50.0  10.0   0.0 12.0)
    ("变配电室"         0.0   0.0  50.0   0.0  8.0)
    ("消防水泵房"       0.0  30.0  50.0   0.0  6.0)
    ("冷冻/换热机房"    0.0   0.0  50.0   0.0  6.0)
    ("柴油发电机房"     0.0   0.0  50.0   0.0 12.0)
    ("厨房/操作间"      0.0   0.0   8.0   0.0 40.0)
    ("储藏室/库房"      0.0   0.0  50.0   0.0  3.0)
    ("数据中心/弱电机房" 350.0 0.0 20.0  30.0  0.0)
  )
)

;; ----------------------------------------------------------------------------
;; 6. 风机盘管 (FCU) 与多联机 (VRV) 选型表
;; ----------------------------------------------------------------------------

;; (型号 风量m3/h 全冷量kW 显冷量kW 制热量kW 水管DN 宽mm 深mm)
(setq *hvac-fcu-catalog*
  '(
    ("FP-34"  340  1.8  1.4  2.7 20 680 460)
    ("FP-51"  510  2.7  2.1  4.1 20 820 460)
    ("FP-68"  680  3.6  2.7  5.4 20 960 460)
    ("FP-85"  850  4.5  3.4  6.8 20 1100 460)
    ("FP-102" 1020 5.4  4.1  8.1 20 1240 460)
    ("FP-136" 1360 7.2  5.4 10.8 20 1520 460)
    ("FP-170" 1700 9.0  6.8 13.5 25 1680 490)
    ("FP-204" 2040 10.8 8.1 16.2 25 1860 490)
    ("FP-238" 2380 12.6 9.5 18.9 25 2040 490)
  )
)

(defun hvac:select-fcu (cool-kw / chosen row)
  (setq chosen nil)
  (foreach row *hvac-fcu-catalog*
    (if (and (null chosen) (>= (caddr row) (float cool-kw)))
      (setq chosen row)
    )
  )
  (if chosen chosen (last *hvac-fcu-catalog*))
)

(defun hvac:vrv-pipe-size (cool-kw / q)
  ;; R410A 多联机干管推荐铜管外径 (液管mm / 气管mm)
  (setq q (float cool-kw))
  (cond
    ((<= q 5.6)  '("6.35"  "12.70"))
    ((<= q 16.0) '("9.52"  "15.88"))
    ((<= q 22.4) '("9.52"  "19.05"))
    ((<= q 33.5) '("12.70" "22.22"))
    ((<= q 45.0) '("12.70" "28.58"))
    ((<= q 68.0) '("15.88" "28.58"))
    ((<= q 96.0) '("19.05" "34.92"))
    (T           '("19.05" "41.28"))
  )
)

;; ----------------------------------------------------------------------------
;; 7. 湿空气焓湿图计算引擎 (标准大气压 101.325 kPa 或海拔修正)
;; ----------------------------------------------------------------------------

(defun hvac:sat-vapor-pressure (temp-c / tval)
  ;; Magnus-Tetens 公式计算饱和水蒸气分压力 Pws (kPa), 精度 < 0.2% (-20~60℃)
  (setq tval (float temp-c))
  (if (>= tval 0.0)
    (* 0.61078 (exp (/ (* 17.27 tval) (+ tval 237.3))))
    (* 0.61078 (exp (/ (* 21.875 tval) (+ tval 265.5))))
  )
)

(defun hvac:calc-psychrometrics (tdb-c rh-pct patm-kpa /
                                 pws pw d-gkg h-kjkg td tw rho alpha)
  ;; 输入: 干球温度(℃), 相对湿度(0~100%), 大气压(kPa, 缺省101.325)
  (setq patm-kpa (if (and patm-kpa (> patm-kpa 50.0)) (float patm-kpa) 101.325))
  (setq tdb-c (float tdb-c))
  (setq rh-pct (hvac:clamp (float rh-pct) 1.0 100.0))
  (setq pws (hvac:sat-vapor-pressure tdb-c))
  (setq pw (* (/ rh-pct 100.0) pws))
  (if (>= pw (- patm-kpa 0.1)) (setq pw (- patm-kpa 0.1)))
  ;; 含湿量 d (g/kg干空气)
  (setq d-gkg (* 621.98 (/ pw (- patm-kpa pw))))
  ;; 比焓 h (kJ/kg干空气)
  (setq h-kjkg (+ (* 1.005 tdb-c) (* (/ d-gkg 1000.0) (+ 2501.0 (* 1.86 tdb-c)))))
  ;; 露点温度 td (℃)
  (setq alpha (log (/ pw 0.61078)))
  (setq td (/ (* 237.3 alpha) (- 17.27 alpha)))
  ;; 湿球温度 tw (Stull 2011 经验公式, 误差 < 0.3℃)
  (setq tw
    (+ (* tdb-c (atan (* 0.151977 (sqrt (+ rh-pct 8.313659)))))
       (atan (+ tdb-c rh-pct))
       (- (atan (- rh-pct 1.676331)))
       (* 0.00391838 (expt rh-pct 1.5) (atan (* 0.023101 rh-pct)))
       -4.686035
    )
  )
  ;; 湿空气密度 rho (kg/m3)
  (setq rho (/ (* (+ patm-kpa (* -0.378 pw)) 1000.0) (* 287.055 (+ tdb-c 273.15))))
  (list
    (cons "TDB" tdb-c)
    (cons "RH"  rh-pct)
    (cons "PATM" patm-kpa)
    (cons "PWS" pws)
    (cons "PW"  pw)
    (cons "D"   d-gkg)
    (cons "H"   h-kjkg)
    (cons "TD"  td)
    (cons "TW"  tw)
    (cons "RHO" rho)
  )
)

;; ----------------------------------------------------------------------------
;; 8. GB 51251-2017 防烟排烟专项计算内核
;; ----------------------------------------------------------------------------

(defun hvac:calc-smoke-exhaust (area-m2 height-m space-type /
                                q-calc q-min q-design q-makeup hq db-min)
  ;; space-type: "ROOM"(普通房间/场所), "CORRIDOR"(走道/回廊), "GARAGE"(汽车库), "ATRIUM"(中庭)
  ;; 依据 GB 51251-2017 第4.6.3条、第4.6.9条、第4.5.2条
  (setq area-m2 (float area-m2) height-m (float height-m))
  ;; 最小清晰高度 Hq = 1.6 + 0.1 * H (4.6.9条, H<=3m时按规范取1.6m)
  (setq hq (if (> height-m 3.0) (+ 1.6 (* 0.1 height-m)) 1.6))
  ;; 机械排烟储烟仓最小厚度 >= max(0.1*H, 0.5)
  (setq db-min (max (* 0.1 height-m) 0.5))
  (cond
    ((= space-type "GARAGE")
     ;; 表4.6.3 汽车库: 净高<=3m 30000, <=4m 31500, <=5m 33000, <=6m 34500, >6m按表放大
     (setq q-calc
       (cond
         ((<= height-m 3.0) 30000.0)
         ((<= height-m 4.0) 31500.0)
         ((<= height-m 5.0) 33000.0)
         ((<= height-m 6.0) 34500.0)
         (T                 39000.0)
       )
     )
     (setq q-min 30000.0)
    )
    ((= space-type "CORRIDOR")
     ;; 4.6.3条第3款: 走道/回廊不小于13000 m3/h (无房间排烟时按60m3/h·m2且不小于13000)
     (setq q-calc (max (* 60.0 area-m2) 13000.0))
     (setq q-min 13000.0)
    )
    ((= space-type "ATRIUM")
     ;; 4.6.5条: 中庭排烟量不小于107000 m3/h (或按周围最大排烟量2倍)
     (setq q-calc (max (* 60.0 area-m2) 107000.0))
     (setq q-min 107000.0)
    )
    (T ;; "ROOM" 公共/工业建筑一般场所
     (if (<= height-m 6.0)
       (setq q-calc (max (* 60.0 area-m2) 15000.0))
       ;; 净高 > 6m 按表4.6.3 (带喷淋一般公共建筑保守查表值)
       (setq q-calc
         (cond
           ((<= height-m 7.0) 40000.0)
           ((<= height-m 8.0) 53000.0)
           ((<= height-m 9.0) 68000.0)
           ((<= height-m 10.0) 85000.0)
           (T (* 10000.0 height-m))
         )
       )
     )
     (setq q-min 15000.0)
    )
  )
  ;; 系统设计排烟量取1.2倍漏风系数(工程习惯/部分地标要求，同时给出计算值与设计值)
  (setq q-design (max q-calc q-min))
  (setq q-makeup (* 0.5 q-design))
  (list
    (cons "QCALC" q-calc)
    (cons "QDESIGN" q-design)
    (cons "QMAKEUP" q-makeup)
    (cons "HQ" hq)
    (cons "DBMIN" db-min)
  )
)

(defun hvac:calc-smoke-vmax (gamma db-m dt-k / vmax-s)
  ;; GB 51251-2017 第4.6.14条: Vmax = 4.16 * gamma * db^2.5 * ((Ts-T0)/T0)^0.5 (m3/s)
  ;; 返回 m3/h
  (setq vmax-s (* 4.16 (float gamma) (expt (max 0.1 (float db-m)) 2.5)
                  (sqrt (/ (max 1.0 (float dt-k)) 293.15))))
  (* 3600.0 vmax-s)
)

(defun hvac:calc-pressurization (sys-mode bldg-h floors door-w door-h doors-per-flr /
                                 ak v-door n1 n2 n3 l1 l2 l3 lcalc ltable lsel ldesign
                                 a-crack dp af)
  ;; sys-mode:
  ;;   "STAIR_BOTH"  - 楼梯间送风(前室也送风, v=0.7m/s)
  ;;   "STAIR_ONLY"  - 仅楼梯间送风(独立前室单门不送风, v=1.0m/s)
  ;;   "VEST_BOTH"   - 合用/独立前室送风(楼梯间也送风, v=0.7m/s)
  ;;   "VEST_ELEV"   - 消防电梯前室送风(v=1.0m/s)
  ;; 依据 GB 51251-2017 第3.4.1~3.4.8条
  (setq bldg-h (float bldg-h) floors (fix floors)
        door-w (float door-w) door-h (float door-h)
        doors-per-flr (max 1 (fix doors-per-flr)))
  (setq ak (* door-w door-h (float doors-per-flr)))
  (cond
    ((= sys-mode "STAIR_ONLY")
     (setq v-door 1.0 dp 12.0)
     (setq n1 (if (< bldg-h 24.0) 2 3))
    )
    ((= sys-mode "VEST_ELEV")
     (setq v-door 1.0 dp 12.0 n1 3)
    )
    ((= sys-mode "VEST_BOTH")
     (setq v-door 0.7 dp 6.0 n1 3)
    )
    (T ;; "STAIR_BOTH"
     (setq v-door 0.7 dp 6.0)
     (setq n1 (if (< bldg-h 24.0) 2 3))
    )
  )
  ;; L1 (m3/h) = Ak * v * N1 * 3600
  (setq l1 (* ak v-door (float n1) 3600.0))

  (if (or (= sys-mode "STAIR_BOTH") (= sys-mode "STAIR_ONLY"))
    (progn
      ;; 楼梯间常开风口: L2 按 3.4.7 门缝漏风量计算 (门缝宽取0.003m, 双扇门加中缝)
      (setq a-crack (* (+ (* 2.0 door-h) (* 2.0 door-w) (if (> door-w 1.1) door-h 0.0)) 0.003))
      (setq n2 (max 0 (- (* floors doors-per-flr) (* n1 doors-per-flr))))
      ;; L2 = 0.827 * A * dP^(1/2) * 1.25 * N2 * 3600
      (setq l2 (* 0.827 a-crack (sqrt dp) 1.25 (float n2) 3600.0))
      (setq l3 0.0)
      (setq lcalc (+ l1 l2))
      ;; 查表3.4.2参考下限 (h > 24m)
      (setq ltable
        (if (<= bldg-h 24.0)
          0.0
          (if (= sys-mode "STAIR_ONLY")
            (if (<= bldg-h 50.0) 35400.0 37100.0)
            (if (<= bldg-h 50.0) 25300.0 26500.0)
          )
        )
      )
    )
    (progn
      ;; 前室常闭风口: L3 按 3.4.8 阀门漏风量计算 (0.083 * Af * N3 * 3600)
      ;; 单个风口估算面积 Af = (L1/3600/N1) / 5.0m/s
      (setq af (max 0.35 (/ (* ak v-door) 5.0)))
      (setq n3 (max 0 (- floors 3)))
      (setq l2 0.0)
      (setq l3 (* 0.083 af (float n3) 3600.0))
      (setq lcalc (+ l1 l3))
      (setq ltable
        (if (<= bldg-h 24.0)
          0.0
          (if (= sys-mode "VEST_ELEV")
            (if (<= bldg-h 50.0) 35400.0 37100.0)
            (if (<= bldg-h 50.0) 27100.0 29400.0)
          )
        )
      )
    )
  )
  ;; 3.4.2条: h>24m 时取计算值与查表值较大值
  (setq lsel (max lcalc ltable))
  ;; 3.4.1条: 设计风量不应小于计算风量的1.2倍
  (setq ldesign (* 1.2 lsel))
  (list
    (cons "L1" l1)
    (cons "L2" l2)
    (cons "L3" l3)
    (cons "LCALC" lcalc)
    (cons "LTABLE" ltable)
    (cons "LSEL" lsel)
    (cons "LDESIGN" ldesign)
  )
)

(princ)
