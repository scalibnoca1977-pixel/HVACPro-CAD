;;; ============================================================================
;;; GeekLab 暖通社 - 23_hvac_design_pro.lsp
;;; 对标天正暖通 T-HVAC / 鸿业暖通 / SMACNA 的 18 项暖通深化与施工图实战命令
;;; 命令清单 (18项):
;;;   FGLD(风/水管穿墙留洞+提资表)  FGPX(风管顶平/底平偏心变径)  FGBD(风管支吊架自动布置)
;;;   SGBD(水管支吊架自动布置)      SGPJ(管道坡度标注与标高反算) FGPZ(管综碰撞扫描+净距表)
;;;   FGYL(风管最不利环路阻力计算书) SGYL(水管最不利环路扬程计算书) FKXH(智能风口选型与射程校核)
;;;   SFJS(车库/机房平时及事故通风) RSJS(散热器/风幕机选型计算)   JZZB(制冷机房总负荷水流量汇总)
;;;   GRHS(地源热泵地埋管钻孔初算)  XFLJ(新风热回收风量与压降)   PYFQ(GB51251防烟分区面积核查)
;;;   FDBH(防火阀/风阀自动编号+表)  KTSY(扫描图面自动生成零多余图例) GCTZ(暖通向建/结/电三专业提资表)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 纯标准暖通深化计算引擎函数 (供自动化单元测试与真实图纸校验调用)
;; ----------------------------------------------------------------------------

(defun hvac:opening-size (w h insul is-duct / margin ow oh)
  ;; 按施工图规范计算穿墙/穿楼板预留孔洞尺寸 (每侧加保温层+安装余量，按 50mm 模数圆整)
  (setq margin (if is-duct (+ (* 2.0 insul) 150.0) (+ (* 2.0 insul) 100.0))
        ow (* 50.0 (float (fix (+ (/ (+ (float w) margin) 50.0) 0.99))))
        oh (* 50.0 (float (fix (+ (/ (+ (float h) margin) 50.0) 0.99)))))
  (list (fix ow) (fix oh))
)

(defun hvac:duct-hanger-spacing (max-side / sp steel)
  ;; GB 50243-2016 金属矩形风管水平支吊架最大间距 (m) 与推荐角钢型号
  (cond
    ((<= max-side 400.0)  (list 3.0 "L30x3"))
    ((<= max-side 1000.0) (list 3.0 "L40x4"))
    ((<= max-side 1250.0) (list 2.5 "L40x4"))
    ((<= max-side 2000.0) (list 2.0 "L50x5"))
    (T                    (list 1.5 "[8槽钢"))
  )
)

(defun hvac:pipe-hanger-spacing (dn / sp)
  ;; GB 50242 / GB 50243 钢管水平支架最大间距 (m, 保温管道)
  (cond
    ((<= dn 25)  2.0)
    ((<= dn 40)  2.5)
    ((<= dn 65)  3.0)
    ((<= dn 80)  4.0)
    ((<= dn 100) 4.5)
    ((<= dn 150) 6.0)
    ((<= dn 200) 7.0)
    (T           8.0)
  )
)

(defun hvac:calc-duct-loop (segs / tot-len tot-dp-f tot-dp-l s q w h len zeta v de r-pm dp-f dp-l details)
  ;; 纯函数计算风管最不利环路详细阻力:
  ;; segs = ((name q_m3h w_mm h_mm len_m zeta_sum) ...)
  ;; 返回 (tot-len tot-dp-f tot-dp-l tot-dp fan-pa details)
  (setq tot-len 0.0 tot-dp-f 0.0 tot-dp-l 0.0 details nil)
  (foreach s segs
    (setq q (float (nth 1 s)) w (float (nth 2 s)) h (float (nth 3 s))
          len (float (nth 4 s)) zeta (float (nth 5 s))
          v (/ q (* 3600.0 (/ w 1000.0) (/ h 1000.0)))
          de (/ (* 2.0 w h) (+ w h))
          ;; 标准镀锌钢板比摩阻近似式 (k=0.15mm, rho=1.2 kg/m3)
          r-pm (* (/ 0.022 (max 0.05 (/ de 1000.0))) (* 0.5 1.2 v v))
          dp-f (* r-pm len)
          dp-l (* zeta 0.5 1.2 v v)
          tot-len (+ tot-len len)
          tot-dp-f (+ tot-dp-f dp-f)
          tot-dp-l (+ tot-dp-l dp-l))
    (setq details (append details
      (list (list (nth 0 s) (strcat (itoa (fix w)) "x" (itoa (fix h)))
                  (hvac:num-str q 0) (hvac:num-str v 2) (hvac:num-str len 1)
                  (hvac:num-str r-pm 2) (hvac:num-str dp-f 1) (hvac:num-str dp-l 1)
                  (hvac:num-str (+ dp-f dp-l) 1)))))
  )
  (list tot-len tot-dp-f tot-dp-l (+ tot-dp-f tot-dp-l) (* 1.15 (+ tot-dp-f tot-dp-l)) details)
)

(defun hvac:calc-pipe-loop (segs equip-kpa / tot-len tot-dp-f tot-dp-l s q-m3h dn len zeta v d-m r-pm dp-f dp-l tot-kpa head-m details)
  ;; 纯函数计算空调水系统最不利环路阻力与水泵扬程:
  ;; segs = ((name flow_m3h dn_mm len_m zeta_sum) ...)
  (setq tot-len 0.0 tot-dp-f 0.0 tot-dp-l 0.0 details nil)
  (foreach s segs
    (setq q-m3h (float (nth 1 s)) dn (float (nth 2 s))
          len (float (nth 3 s)) zeta (float (nth 4 s))
          d-m (/ dn 1000.0)
          v (/ q-m3h (* 3600.0 0.25 pi d-m d-m))
          ;; Hazen-Williams / Darcy 钢管 (k=0.2mm, rho=998 kg/m3)
          r-pm (* (/ 0.025 (max 0.015 d-m)) (* 0.5 998.0 v v))
          dp-f (/ (* r-pm len) 1000.0) ;; kPa
          dp-l (/ (* zeta 0.5 998.0 v v) 1000.0) ;; kPa
          tot-len (+ tot-len len)
          tot-dp-f (+ tot-dp-f dp-f)
          tot-dp-l (+ tot-dp-l dp-l))
    (setq details (append details
      (list (list (nth 0 s) (strcat "DN" (itoa (fix dn)))
                  (hvac:num-str q-m3h 1) (hvac:num-str v 2) (hvac:num-str len 1)
                  (hvac:num-str r-pm 0) (hvac:num-str dp-f 2) (hvac:num-str dp-l 2)))))
  )
  (setq tot-kpa (+ tot-dp-f tot-dp-l (float equip-kpa))
        head-m (* 1.10 (/ tot-kpa 9.80665)))
  (list tot-len tot-dp-f tot-dp-l tot-kpa head-m details)
)

(defun hvac:select-diffuser (flow-m3h ceiling-h / neck-sizes d area v-neck throw-m dp-pa chosen)
  ;; 根据单个风口风量 (m3/h) 与层高 (m) 智能选型方形散流器 (颈部风速 2.5~4.5 m/s)
  (setq neck-sizes '(150 200 250 300 350 400 450 500 600) chosen nil)
  (foreach d neck-sizes
    (if (null chosen)
      (progn
        (setq area (* (/ (float d) 1000.0) (/ (float d) 1000.0))
              v-neck (/ (float flow-m3h) (* 3600.0 area)))
        (if (<= v-neck 4.2)
          (setq chosen (list d v-neck (* 1.15 v-neck (sqrt area) 2.6) (* 2.2 0.5 1.2 v-neck v-neck)))
        )
      )
    )
  )
  (if (null chosen)
    (progn
      (setq d 600 area 0.36 v-neck (/ (float flow-m3h) (* 3600.0 area)))
      (setq chosen (list d v-neck (* 1.15 v-neck 0.6 2.6) (* 2.2 0.5 1.2 v-neck v-neck)))
    )
  )
  chosen
)

(defun hvac:calc-gshp-boreholes (cool-kw heat-kw q-per-m depth-m / peak-kw len-tot n-holes area-m2)
  ;; 地源热泵地埋管垂直双 U 钻孔初算 (典型换热量 40~55 W/m, 孔距 4.5m x 4.5m = 20.25 m2/孔)
  (setq peak-kw (max (* (float cool-kw) 1.22) (* (float heat-kw) 0.78))
        len-tot (/ (* peak-kw 1000.0) (max 20.0 (float q-per-m)))
        n-holes (fix (+ (/ len-tot (max 40.0 (float depth-m))) 0.99))
        area-m2 (* (float n-holes) 20.25))
  (list peak-kw len-tot n-holes area-m2)
)

(defun hvac:smoke-zone-limit (clear-h / max-area max-len)
  ;; GB 51251-2017 表 4.2.4 防烟分区最大允许面积与最大长边长度
  (cond
    ((<= clear-h 3.0) (list 500.0 24.0))
    ((<= clear-h 6.0) (list 1000.0 36.0))
    (T                (list 2000.0 60.0))
  )
)

;; ----------------------------------------------------------------------------
;; 1. FGLD - 风管/水管穿墙、穿楼板预留孔洞自动生成与留洞提资表
;; ----------------------------------------------------------------------------

(defun c:FGLD (/ kind w h insul elev sz ow oh pt lay sc rows idx tag csv-p tbl-pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Duct Pipe")
  (setq kind (getkword "\n留洞专业管线类型 [风管留洞(Duct)/水管套管留洞(Pipe)] <Duct>: "))
  (if (null kind) (setq kind "Duct"))
  (setq w (cond ((getreal "\n管线宽度或外径 (mm) <800>: ")) (800.0))
        h (if (= kind "Duct") (cond ((getreal "\n风管高度 (mm) <400>: ")) (400.0)) w)
        insul (cond ((getreal "\n保温层厚度 (mm) <30>: ")) (30.0))
        elev (getstring "\n洞底标高 (如 H+2.80 或 本层板) <H+2.80>: "))
  (if (= (hvac:str-trim elev) "") (setq elev "H+2.80"))
  (setq sz (hvac:opening-size w h insul (= kind "Duct"))
        ow (car sz) oh (cadr sz)
        lay (hvac:ensure-layer "H-OPENING" 1 "Continuous" 30)
        sc (if *hvac-scale* (float *hvac-scale*) 100.0)
        rows nil idx 1)
  (princ (strcat "\n[FGLD] 推荐预留洞尺寸: " (itoa ow) "x" (itoa oh) " mm (已计保温+安装余量)"))
  (while (setq pt (getpoint "\n点选穿墙/穿板留洞中心位置 [回车生成留洞提资表]: "))
    (setq tag (strcat "KD-" (hvac:zero-pad idx 2)))
    ;; 绘制标准留洞方框+对角斜线+编号标高
    (hvac:make-lwpoly
      (list (list (- (car pt) (* 0.5 ow)) (- (cadr pt) (* 0.5 oh)))
            (list (+ (car pt) (* 0.5 ow)) (- (cadr pt) (* 0.5 oh)))
            (list (+ (car pt) (* 0.5 ow)) (+ (cadr pt) (* 0.5 oh)))
            (list (- (car pt) (* 0.5 ow)) (+ (cadr pt) (* 0.5 oh))))
      T lay (* 0.25 sc) nil)
    (hvac:make-line (list (- (car pt) (* 0.5 ow)) (- (cadr pt) (* 0.5 oh)) 0.0)
                    (list (+ (car pt) (* 0.5 ow)) (+ (cadr pt) (* 0.5 oh)) 0.0) lay nil)
    (hvac:make-text (list (+ (car pt) (* 0.5 ow) (* 1.2 sc)) (cadr pt) 0.0)
                    (strcat tag " " (itoa ow) "x" (itoa oh) " " elev) (* 2.5 sc) 0.0 lay nil)
    (setq rows (append rows
      (list (list tag (if (= kind "Duct") "暖通风管" "暖通水管")
                  (strcat (itoa (fix w)) "x" (itoa (fix h)))
                  (strcat (itoa ow) "x" (itoa oh)) elev)))
          idx (1+ idx))
  )
  (if rows
    (progn
      (if (setq tbl-pt (getpoint "\n点选插入留洞提资表 [回车跳过]: "))
        (hvac:draw-table tbl-pt "暖通专业预留孔洞提资表 (GeekLab FGLD)"
          '("洞口编号" "系统类型" "管线尺寸(mm)" "留洞尺寸(mm)" "洞底标高")
          '(16 18 20 22 18) rows "H-TABLE")
      )
      (initget "Yes No")
      (if (= (getkword "\n是否导出留洞提资表 Excel CSV? [Yes/No] <No>: ") "Yes")
        (if (setq csv-p (getfiled "导出留洞提资表 (CSV)" "GeekLab_预留孔洞提资表.csv" "csv" 1))
          (hvac:write-csv csv-p '("洞口编号" "系统类型" "管线尺寸(mm)" "留洞尺寸(mm)" "洞底标高") rows)
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 2. FGPX - 风管平面对齐偏心变径绘制 (左侧齐平/右侧齐平/居中对齐)
;; ----------------------------------------------------------------------------

(defun c:FGPX (/ w1 w2 len align pt1 ang lay a-perp p1l p1r p2l p2r off)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq w1 (cond ((getreal "\n上游风管宽度 W1(mm) <800>: ")) (800.0))
        w2 (cond ((getreal "\n下游风管宽度 W2(mm) <500>: ")) (500.0))
        len (cond ((getreal "\n变径过渡长度 L(mm) <500>: ")) (500.0)))
  (initget "Left Right Center")
  (setq align (getkword "\n贴边对齐方式 [左侧齐平(Left)/右侧齐平(Right)/中心对称(Center)] <Left>: "))
  (if (null align) (setq align "Left"))
  (setq pt1 (getpoint "\n指定变径起点中心: "))
  (if pt1
    (progn
      (setq ang (getangle pt1 "\n指定风管前进方向: "))
      (if (null ang) (setq ang 0.0))
      (setq lay (hvac:ensure-layer "H-DUCT-SF" 7 "Continuous" 35)
            a-perp (+ ang (* 0.5 pi))
            off (cond ((= align "Left")  (* 0.5 (- w1 w2)))
                      ((= align "Right") (* -0.5 (- w1 w2)))
                      (T 0.0))
            p1l (polar pt1 a-perp (* 0.5 w1))
            p1r (polar pt1 (+ a-perp pi) (* 0.5 w1))
            p2l (polar (polar (polar pt1 ang len) a-perp off) a-perp (* 0.5 w2))
            p2r (polar (polar (polar pt1 ang len) a-perp off) (+ a-perp pi) (* 0.5 w2)))
      (hvac:make-lwpoly (list p1l p2l p2r p1r) T lay 0.0 nil)
      (princ (strcat "\n[FGPX] 已绘制 " align " 对齐风管偏心变径 (" (itoa (fix w1)) "->" (itoa (fix w2)) " L=" (itoa (fix len)) ")。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 3. FGBD - 风管水平支吊架按 GB 50243 间距沿线自动布置与统计
;; ----------------------------------------------------------------------------

(defun c:FGBD (/ w spec sp-m steel ss i ent pts k p1 p2 d ang cur pos lay sc cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq w (cond ((getreal "\n风管长边尺寸 (mm) <800>: ")) (800.0))
        spec (hvac:duct-hanger-spacing w)
        sp-m (car spec) steel (cadr spec))
  (princ (strcat "\n[FGBD] 按 GB 50243 规范: 最大支架间距=" (hvac:num-str sp-m 1) "m | 推荐横担=" steel))
  (princ "\n请框选风管中心线 (LINE/LWPOLYLINE): ")
  (if (setq ss (ssget '((0 . "LINE,LWPOLYLINE"))))
    (progn
      (setq lay (hvac:ensure-layer "H-HANGER" 7 "Continuous" 25)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i)
              pts (if (= (cdr (assoc 0 (entget ent))) "LINE")
                    (list (cdr (assoc 10 (entget ent))) (cdr (assoc 11 (entget ent))))
                    (hvac:lwpoly-verts ent))
              k 0)
        (while (< k (1- (length pts)))
          (setq p1 (nth k pts) p2 (nth (1+ k) pts)
                d (distance p1 p2) ang (angle p1 p2)
                cur (* 0.5 (* sp-m 1000.0)))
          (while (< cur d)
            (setq pos (polar p1 ang cur))
            (hvac:make-line (polar pos (+ ang (* 0.5 pi)) (* 0.65 w))
                            (polar pos (- ang (* 0.5 pi)) (* 0.65 w)) lay nil)
            (hvac:make-circle (polar pos (+ ang (* 0.5 pi)) (* 0.65 w)) (* 0.8 sc) lay nil)
            (hvac:make-circle (polar pos (- ang (* 0.5 pi)) (* 0.65 w)) (* 0.8 sc) lay nil)
            (setq cnt (1+ cnt) cur (+ cur (* sp-m 1000.0)))
          )
          (setq k (1+ k))
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[FGBD] 沿风管共自动布置 " (itoa cnt) " 副风管支吊架 (" steel "，间距 " (hvac:num-str sp-m 1) "m)。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 4. SGBD - 水管支吊架按管径规范间距沿线自动布置
;; ----------------------------------------------------------------------------

(defun c:SGBD (/ dn sp-m ss i ent pts k p1 p2 d ang cur pos lay sc cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq dn (cond ((getint "\n输入水管公称直径 DN <100>: ")) (100))
        sp-m (hvac:pipe-hanger-spacing dn))
  (princ (strcat "\n[SGBD] DN" (itoa dn) " 保温钢管支架最大间距 = " (hvac:num-str sp-m 1) " m"))
  (princ "\n请框选水管中心线 (LINE/LWPOLYLINE): ")
  (if (setq ss (ssget '((0 . "LINE,LWPOLYLINE"))))
    (progn
      (setq lay (hvac:ensure-layer "H-HANGER" 7 "Continuous" 25)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i)
              pts (if (= (cdr (assoc 0 (entget ent))) "LINE")
                    (list (cdr (assoc 10 (entget ent))) (cdr (assoc 11 (entget ent))))
                    (hvac:lwpoly-verts ent))
              k 0)
        (while (< k (1- (length pts)))
          (setq p1 (nth k pts) p2 (nth (1+ k) pts)
                d (distance p1 p2) ang (angle p1 p2)
                cur (* 0.5 (* sp-m 1000.0)))
          (while (< cur d)
            (setq pos (polar p1 ang cur))
            (hvac:make-line (polar pos (+ ang (* 0.5 pi)) (* 2.5 sc))
                            (polar pos (- ang (* 0.5 pi)) (* 2.5 sc)) lay nil)
            (setq cnt (1+ cnt) cur (+ cur (* sp-m 1000.0)))
          )
          (setq k (1+ k))
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[SGBD] 沿 DN" (itoa dn) " 水管共布置 " (itoa cnt) " 副支架 (间距 " (hvac:num-str sp-m 1) "m)。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 5. SGPJ - 冷凝水/采暖水管坡度标注与起终点标高自动反算
;; ----------------------------------------------------------------------------

(defun c:SGPJ (/ slope h1 pt1 pt2 len-m h2 mid ang sc lay)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq slope (cond ((getreal "\n输入管道坡度 i (如冷凝水 0.01 / 热水 0.003) <0.01>: ")) (0.01))
        h1 (cond ((getreal "\n输入起点管底标高 H1(m) <3.20>: ")) (3.20))
        pt1 (getpoint "\n点选管道高点(起点): "))
  (if pt1 (setq pt2 (getpoint pt1 "\n点选管道低点(终点): ")))
  (if (and pt1 pt2)
    (progn
      (setq len-m (/ (distance pt1 pt2) 1000.0)
            h2 (- h1 (* len-m slope))
            mid (hvac:midpt pt1 pt2)
            ang (angle pt1 pt2)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
      (hvac:make-line (polar mid (+ ang pi) (* 4.0 sc)) (polar mid ang (* 4.0 sc)) lay nil)
      (hvac:make-line (polar mid ang (* 4.0 sc)) (polar (polar mid ang (* 4.0 sc)) (+ ang 2.7) (* 2.2 sc)) lay nil)
      (hvac:make-text (polar mid (+ ang (* 0.5 pi)) (* 1.5 sc))
                      (strcat "i=" (hvac:num-str slope 3) " L=" (hvac:num-str len-m 1) "m")
                      (* 2.5 sc) (hvac:normalize-readable-ang ang) lay nil)
      (hvac:make-text pt1 (strcat "H+" (hvac:num-str h1 3)) (* 2.5 sc) 0.0 lay nil)
      (hvac:make-text pt2 (strcat "H+" (hvac:num-str h2 3)) (* 2.5 sc) 0.0 lay nil)
      (princ (strcat "\n[SGPJ] 管长 " (hvac:num-str len-m 2) "m | 坡度 i=" (hvac:num-str slope 3)
                     " | 落差 " (hvac:num-str (* len-m slope 1000.0) 0) "mm | 终点标高 H=" (hvac:num-str h2 3) "m"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 6. FGPZ - 机电管综平面碰撞扫描 (风管-水管交叉冲突检测与标圈报告)
;; ----------------------------------------------------------------------------

(defun c:FGPZ (/ ss1 ss2 i j e1 e2 d1 d2 ip hits lay sc pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[FGPZ] 第 1 步: 请框选第一组管线 (如风管 H-DUCT-*): ")
  (setq ss1 (ssget '((0 . "LINE"))))
  (princ "\n[FGPZ] 第 2 步: 请框选第二组管线 (如水管/桥架 H-PIPE-*): ")
  (setq ss2 (ssget '((0 . "LINE"))))
  (if (and ss1 ss2)
    (progn
      (setq lay (hvac:ensure-layer "GL-CLASH" 1 "Continuous" 35)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            hits nil i 0)
      (while (< i (sslength ss1))
        (setq e1 (ssname ss1 i) d1 (entget e1) j 0)
        (while (< j (sslength ss2))
          (setq e2 (ssname ss2 j) d2 (entget e2))
          (if (/= e1 e2)
            (if (setq ip (inters (cdr (assoc 10 d1)) (cdr (assoc 11 d1))
                                 (cdr (assoc 10 d2)) (cdr (assoc 11 d2)) T))
              (progn
                (hvac:make-circle ip (* 4.5 sc) lay nil)
                (setq hits (append hits
                  (list (list (strcat "CL-" (itoa (1+ (length hits))))
                              (cdr (assoc 8 d1)) (cdr (assoc 8 d2))
                              (strcat (hvac:num-str (car ip) 0) "," (hvac:num-str (cadr ip) 0))))))
              )
            )
          )
          (setq j (1+ j))
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[FGPZ] 管综交叉碰撞扫描完成: 共检出 " (itoa (length hits)) " 处平面交叉点 (已标圈于 GL-CLASH)。"))
      (if (and hits (setq pt (getpoint "\n点选插入管综交叉碰撞核查表 [回车跳过]: ")))
        (hvac:draw-table pt "暖通管综平面交叉碰撞核查表 (GeekLab FGPZ)"
          '("碰撞号" "管线A图层" "管线B图层" "交叉坐标(X,Y)")
          '(14 24 24 26) hits "H-TABLE")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 7. FGYL - 风管系统最不利环路详细沿程+局部阻力计算书 (对标 SMACNA/鸿业)
;; ----------------------------------------------------------------------------

(defun c:FGYL (/ segs idx q w h len zeta res rows pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n--- GeekLab 风管最不利环路阻力计算书 (FGYL) ---")
  (setq segs nil idx 1)
  (while (setq q (getreal (strcat "\n第 " (itoa idx) " 管段风量 Q(m3/h) [回车结束输入并汇总]: ")))
    (setq w (cond ((getreal "  矩形宽 W(mm) <800>: ")) (800.0))
          h (cond ((getreal "  矩形高 H(mm) <400>: ")) (400.0))
          len (cond ((getreal "  管段长度 L(m) <12>: ")) (12.0))
          zeta (cond ((getreal "  管段局部阻力系数之和 zeta <1.5>: ")) (1.5)))
    (setq segs (append segs (list (list (strcat "段" (itoa idx)) q w h len zeta)))
          idx (1+ idx))
  )
  (if (null segs)
    ;; 提供典型办公楼送风主干最不利环路演示算例
    (setq segs '(("段1-主干" 12000 1000 500 18.0 1.8)
                 ("段2-次干" 7200  800  400 14.0 1.5)
                 ("段3-支干" 3200  500  320 10.0 2.0)
                 ("段4-末端" 800   320  200 6.0  2.5)))
  )
  (setq res (hvac:calc-duct-loop segs)
        rows (append (nth 5 res)
          (list (list "合  计" "风机含15%富裕" "-" "-"
                      (hvac:num-str (nth 0 res) 1) "-"
                      (hvac:num-str (nth 1 res) 1) (hvac:num-str (nth 2 res) 1)
                      (strcat (hvac:num-str (nth 3 res) 1) " / 选型 " (hvac:num-str (nth 4 res) 0) " Pa")))))
  (princ (strcat "\n[FGYL] 最不利环路总长=" (hvac:num-str (nth 0 res) 1) "m | 沿程="
                 (hvac:num-str (nth 1 res) 1) "Pa | 局部=" (hvac:num-str (nth 2 res) 1)
                 "Pa | 总阻=" (hvac:num-str (nth 3 res) 1) "Pa | 推荐风机全压(>1.15)="
                 (hvac:num-str (nth 4 res) 0) "Pa"))
  (if (setq pt (getpoint "\n点选插入风管水力计算书表格 [回车跳过]: "))
    (hvac:draw-table pt "风管系统最不利环路水力计算书 (GeekLab FGYL)"
      '("管段" "规格(mm)" "风量m3/h" "风速m/s" "长(m)" "比摩阻" "沿程Pa" "局部Pa" "总阻Pa")
      '(14 16 14 12 10 12 12 12 24) rows "H-TABLE")
  )
  (initget "Yes No")
  (if (= (getkword "\n是否导出风管水力计算书 Excel CSV? [Yes/No] <No>: ") "Yes")
    (if (setq csv-p (getfiled "导出风管水力计算书 (CSV)" "GeekLab_风管最不利环路计算书.csv" "csv" 1))
      (hvac:write-csv csv-p '("管段" "规格" "风量m3/h" "风速m/s" "管长m" "比摩阻Pa/m" "沿程Pa" "局部Pa" "总阻Pa") rows)
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 8. SGYL - 空调水系统最不利环路阻力与水泵扬程计算书
;; ----------------------------------------------------------------------------

(defun c:SGYL (/ segs idx q dn len zeta eq-kpa res rows pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n--- GeekLab 空调水系统最不利环路与水泵扬程计算书 (SGYL) ---")
  (setq segs nil idx 1)
  (while (setq q (getreal (strcat "\n第 " (itoa idx) " 管段流量 G(m3/h) [回车结束输入并汇总]: ")))
    (setq dn (cond ((getint "  公称管径 DN <100>: ")) (100))
          len (cond ((getreal "  供回水总长 L(m) <40>: ")) (40.0))
          zeta (cond ((getreal "  管段局阻系数之和 zeta <4.0>: ")) (4.0)))
    (setq segs (append segs (list (list (strcat "段" (itoa idx)) q dn len zeta)))
          idx (1+ idx))
  )
  (if (null segs)
    (setq segs '(("段1-机房总管" 120.0 200 40.0 6.5)
                 ("段2-主立管"   60.0  150 56.0 4.5)
                 ("段3-水平干管" 24.0  100 48.0 5.0)
                 ("段4-末端支管" 4.5   50  24.0 8.0)))
  )
  (setq eq-kpa (cond ((getreal "\n主机蒸发器+末端盘管+阀门压降总和 (kPa) <120>: ")) (120.0))
        res (hvac:calc-pipe-loop segs eq-kpa)
        rows (append (nth 5 res)
          (list (list "合  计" (strcat "设备压降" (hvac:num-str eq-kpa 0) "kPa") "-" "-"
                      (hvac:num-str (nth 0 res) 1) "-"
                      (hvac:num-str (nth 1 res) 2)
                      (strcat "总" (hvac:num-str (nth 3 res) 1) "kPa / 扬程 " (hvac:num-str (nth 4 res) 1) "m")))))
  (princ (strcat "\n[SGYL] 最不利环路总压降=" (hvac:num-str (nth 3 res) 1)
                 " kPa | 推荐水泵扬程(含1.1安全系数)=" (hvac:num-str (nth 4 res) 1) " mH2O"))
  (if (setq pt (getpoint "\n点选插入水系统扬程计算书表格 [回车跳过]: "))
    (hvac:draw-table pt "空调水系统最不利环路与水泵扬程计算书 (GeekLab SGYL)"
      '("管段" "管径" "流量m3/h" "流速m/s" "长(m)" "比摩阻Pa/m" "沿程kPa" "局部/汇总")
      '(16 14 14 12 10 14 14 28) rows "H-TABLE")
  )
  (initget "Yes No")
  (if (= (getkword "\n是否导出水系统计算书 Excel CSV? [Yes/No] <No>: ") "Yes")
    (if (setq csv-p (getfiled "导出水系统计算书 (CSV)" "GeekLab_水系统扬程计算书.csv" "csv" 1))
      (hvac:write-csv csv-p '("管段" "管径" "流量m3/h" "流速m/s" "长m" "比摩阻Pa/m" "沿程kPa" "局部/汇总") rows)
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 9. FKXH - 智能风口选型 (颈部风速/射程/阻力自动校核)
;; ----------------------------------------------------------------------------

(defun c:FKXH (/ q-tot n-out ch q-each res d v th dp pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-tot (cond ((getreal "\n房间总送风量 (m3/h) <2400>: ")) (2400.0))
        n-out (cond ((getint "\n拟布置风口数量 (个) <4>: ")) (4))
        ch (cond ((getreal "\n房间吊顶高度 (m) <3.0>: ")) (3.0)))
  (if (< n-out 1) (setq n-out 1))
  (setq q-each (/ q-tot (float n-out))
        res (hvac:select-diffuser q-each ch)
        d (nth 0 res) v (nth 1 res) th (nth 2 res) dp (nth 3 res))
  (princ (strcat "\n[FKXH] 单口风量=" (hvac:num-str q-each 0) " m3/h -> 推荐方形散流器颈部 "
                 (itoa d) "x" (itoa d) " mm | 颈部风速=" (hvac:num-str v 2)
                 " m/s | 估算射程=" (hvac:num-str th 1) " m | 阻力=" (hvac:num-str dp 1) " Pa"))
  (setq rows (list
    (list "单口风量 (m3/h)" (hvac:num-str q-each 0))
    (list "推荐散流器颈部尺寸" (strcat (itoa d) "x" (itoa d) " mm"))
    (list "颈部风速 (m/s)" (hvac:num-str v 2))
    (list "估算水平射程 (m)" (hvac:num-str th 1))
    (list "风口局部阻力 (Pa)" (hvac:num-str dp 1))))
  (if (setq pt (getpoint "\n点选插入风口选型结果表 [回车跳过]: "))
    (hvac:draw-table pt "暖通空调风口智能选型表 (GeekLab FKXH)" '("参数项" "选型结果") '(26 24) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 10. SFJS - 地下车库/设备机房平时通风与事故排风计算 (GB 50736 / GB 50016)
;; ----------------------------------------------------------------------------

(defun c:SFJS (/ kind area h vol ach-n ach-e q-n q-e n-jet pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Garage Boiler Chiller Battery")
  (setq kind (getkword "\n空间类型 [地下车库(Garage)/燃气锅炉房(Boiler)/制冷机房(Chiller)/电池储能室(Battery)] <Garage>: "))
  (if (null kind) (setq kind "Garage"))
  (setq area (cond ((getreal "\n防火分区/机房面积 (m2) <1800>: ")) (1800.0))
        h (cond ((getreal "\n空间净高 (m) <3.5>: ")) (3.5))
        vol (* area h))
  (cond
    ((= kind "Garage")  (setq ach-n 6.0  ach-e 6.0))  ;; GB 50736 车库 6次/h (取3m换算)
    ((= kind "Boiler")  (setq ach-n 6.0  ach-e 12.0)) ;; 燃气锅炉房平时6次/事故12次
    ((= kind "Chiller") (setq ach-n 4.0  ach-e 12.0)) ;; 制冷机房平时4次/事故12次
    (T                  (setq ach-n 6.0  ach-e 12.0)) ;; 电池/危化品间事故>=12次
  )
  (setq q-n (if (= kind "Garage") (* area (min h 3.0) ach-n) (* vol ach-n))
        q-e (* vol ach-e)
        n-jet (if (= kind "Garage") (fix (+ (/ area 180.0) 0.99)) 0))
  (princ (strcat "\n[SFJS] " kind " 体积=" (hvac:num-str vol 0) "m3 | 平时排风="
                 (hvac:num-str q-n 0) " m3/h (" (hvac:num-str ach-n 0) "次/h) | 事故排风="
                 (hvac:num-str q-e 0) " m3/h (" (hvac:num-str ach-e 0) "次/h)"
                 (if (> n-jet 0) (strcat " | 诱导风机约 " (itoa n-jet) " 台") "")))
  (setq rows (list
    (list "空间类型与体积" (strcat kind " / " (hvac:num-str vol 0) " m3"))
    (list "平时通风量 (m3/h)" (strcat (hvac:num-str q-n 0) " (" (hvac:num-str ach-n 0) " ACH)"))
    (list "事故排风量 (m3/h)" (strcat (hvac:num-str q-e 0) " (" (hvac:num-str ach-e 0) " ACH)"))
    (list "补风建议量 (m3/h)" (hvac:num-str (* 0.85 q-n) 0))
    (list "诱导风机参考台数" (if (> n-jet 0) (strcat (itoa n-jet) " 台") "不适用"))))
  (if (setq pt (getpoint "\n点选插入通风计算表 [回车跳过]: "))
    (hvac:draw-table pt "平时通风与事故排风计算表 (GeekLab SFJS)" '("计算项目" "结果") '(24 28) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 11. RSJS - 散热器片数与热风幕选型计算 (含朝向/安装附加系数)
;; ----------------------------------------------------------------------------

(defun c:RSJS (/ q-w ts tr ti dt q-piece k-corr n-pcs pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-w (cond ((getreal "\n房间设计采暖热负荷 Q(W) <2200>: ")) (2200.0))
        ts (cond ((getreal "\n供水温度 (C) <75>: ")) (75.0))
        tr (cond ((getreal "\n回水温度 (C) <50>: ")) (50.0))
        ti (cond ((getreal "\n室内设计温度 (C) <18>: ")) (18.0))
        q-piece (cond ((getreal "\n单片散热器标准散热量 (dt=64.5C, W/片) <135>: ")) (135.0))
        dt (- (* 0.5 (+ ts tr)) ti)
        ;; 传热指数 n=1.30，标准工况 dt0=64.5C，附加组装及连接修正 1.05
        k-corr (* (expt (/ (max 10.0 dt) 64.5) 1.30) 0.95)
        n-pcs (fix (+ (/ q-w (max 10.0 (* q-piece k-corr))) 0.99)))
  (princ (strcat "\n[RSJS] 平均温差 dt=" (hvac:num-str dt 1) "C | 修正单片散热量="
                 (hvac:num-str (* q-piece k-corr) 1) " W/片 | 需散热器 " (itoa n-pcs) " 片"))
  (setq rows (list
    (list "房间采暖热负荷 (W)" (hvac:num-str q-w 0))
    (list "供回水/室温工况 (C)" (strcat (hvac:num-str ts 0) "/" (hvac:num-str tr 0) " - " (hvac:num-str ti 0)))
    (list "实际计算温差 dt (C)" (hvac:num-str dt 1))
    (list "实际单片散热量 (W/片)" (hvac:num-str (* q-piece k-corr) 1))
    (list "推荐安装片数 (片)" (itoa n-pcs))))
  (if (setq pt (getpoint "\n点选插入散热器选型计算表 [回车跳过]: "))
    (hvac:draw-table pt "散热器选型计算表 (GeekLab RSJS)" '("计算参数" "数值") '(26 22) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 12. JZZB - 制冷机房总装机容量、冷冻/冷却水流量、电功率与补水量一键汇总
;; ----------------------------------------------------------------------------

(defun c:JZZB (/ q-tot n-ch cop q-each g-chw g-cw p-ch p-sys makeup pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-tot (cond ((getreal "\n项目空调总设计冷负荷 (kW) <3500>: ")) (3500.0))
        n-ch (cond ((getint "\n冷水机组台数 <3>: ")) (3))
        cop (cond ((getreal "\n冷水机组额定 COP <5.8>: ")) (5.8)))
  (if (< n-ch 1) (setq n-ch 1))
  (setq q-each (/ q-tot (float n-ch))
        ;; 冷冻水 dt=5C -> 0.172 m3/(h*kW); 冷却水排热*(1+1/COP), dt=5C
        g-chw (* q-tot 0.172)
        g-cw (* q-tot (+ 1.0 (/ 1.0 (max 2.5 cop))) 0.172)
        p-ch (/ q-tot (max 2.5 cop))
        p-sys (* p-ch 1.32) ;; 含冷冻泵+冷却泵+冷却塔风机约 32%
        makeup (* g-cw 0.015)) ;; 冷却塔蒸发+飘水+排污约 1.5%
  (princ (strcat "\n[JZZB] 冷机 " (itoa n-ch) "x" (hvac:num-str q-each 0) "kW | 冷冻水="
                 (hvac:num-str g-chw 1) "m3/h | 冷却水=" (hvac:num-str g-cw 1)
                 "m3/h | 机房估算总用电=" (hvac:num-str p-sys 1) "kW | 冷却塔补水=" (hvac:num-str makeup 2) "m3/h"))
  (setq rows (list
    (list "总设计冷负荷 / 台数" (strcat (hvac:num-str q-tot 0) " kW (" (itoa n-ch) "x" (hvac:num-str q-each 0) " kW)"))
    (list "冷冻水总流量 (dt=5C)" (strcat (hvac:num-str g-chw 1) " m3/h"))
    (list "冷却水总流量 (dt=5C)" (strcat (hvac:num-str g-cw 1) " m3/h"))
    (list "冷水机组总电功率" (strcat (hvac:num-str p-ch 1) " kW (COP=" (hvac:num-str cop 2) ")"))
    (list "制冷机房估算总配电" (strcat (hvac:num-str p-sys 1) " kW (含水泵冷却塔)"))
    (list "冷却塔小时补水量 (1.5%)" (strcat (hvac:num-str makeup 2) " m3/h"))))
  (if (setq pt (getpoint "\n点选插入制冷机房指标汇总表 [回车跳过]: "))
    (hvac:draw-table pt "制冷机房核心工艺与机电指标汇总表 (GeekLab JZZB)" '("指标名称" "计算值") '(28 32) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 13. GRHS - 地源热泵地埋管钻孔数量、总孔深与占地面积初算
;; ----------------------------------------------------------------------------

(defun c:GRHS (/ qc qh qm dep res pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq qc (cond ((getreal "\n建筑设计冷负荷 (kW) <1200>: ")) (1200.0))
        qh (cond ((getreal "\n建筑设计热负荷 (kW) <900>: ")) (900.0))
        qm (cond ((getreal "\n单位井深延米换热量 (W/m, 典型40~55) <45>: ")) (45.0))
        dep (cond ((getreal "\n单孔垂直钻孔深度 (m, 典型80~120) <100>: ")) (100.0))
        res (hvac:calc-gshp-boreholes qc qh qm dep))
  (princ (strcat "\n[GRHS] 地埋管峰值排热/取热=" (hvac:num-str (nth 0 res) 1) "kW | 总钻孔长度="
                 (hvac:num-str (nth 1 res) 0) "m | 钻孔数=" (itoa (nth 2 res))
                 "口 (单孔" (hvac:num-str dep 0) "m) | 建议占地(4.5m间距)=" (hvac:num-str (nth 3 res) 0) " m2"))
  (setq rows (list
    (list "冷/热设计负荷 (kW)" (strcat (hvac:num-str qc 0) " / " (hvac:num-str qh 0)))
    (list "土壤侧峰值换热量 (kW)" (hvac:num-str (nth 0 res) 1))
    (list "需总钻孔进尺 (m)" (hvac:num-str (nth 1 res) 0))
    (list "推荐双U钻孔数量" (strcat (itoa (nth 2 res)) " 口 (深 " (hvac:num-str dep 0) " m)"))
    (list "埋管区参考占地面积" (strcat (hvac:num-str (nth 3 res) 0) " m2 (4.5x4.5m)"))))
  (if (setq pt (getpoint "\n点选插入地源热泵初算表 [回车跳过]: "))
    (hvac:draw-table pt "地源热泵垂直地埋管初算表 (GeekLab GRHS)" '("项目" "计算结果") '(26 28) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 14. XFLJ - 新风换气机/热回收机组风量平衡与过滤器压降校核
;; ----------------------------------------------------------------------------

(defun c:XFLJ (/ q-fa q-ea eta dp-core dp-flt ratio dp-tot pt rows)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq q-fa (cond ((getreal "\n设计新风量 (m3/h) <5000>: ")) (5000.0))
        q-ea (cond ((getreal "\n设计排风量 (m3/h, 保持微正压通常取新风85%) <4250>: ")) (4250.0))
        eta (cond ((getreal "\n全热回收效率 (%, GB50189>=60%) <65>: ")) (65.0))
        dp-core (cond ((getreal "\n热回收芯体阻力 (Pa) <160>: ")) (160.0))
        dp-flt (cond ((getreal "\n粗效+中效过滤器终阻力 (Pa) <250>: ")) (250.0))
        ratio (* 100.0 (/ q-ea (max 1.0 q-fa)))
        dp-tot (+ dp-core dp-flt 80.0))
  (princ (strcat "\n[XFLJ] 排风/新风比=" (hvac:num-str ratio 1) "% ("
                 (if (and (>= ratio 75.0) (<= ratio 95.0)) "正压合理" "注意房间正负压平衡")
                 ") | 机组机内估算阻力=" (hvac:num-str dp-tot 0) " Pa"))
  (setq rows (list
    (list "新风 / 排风量 (m3/h)" (strcat (hvac:num-str q-fa 0) " / " (hvac:num-str q-ea 0)))
    (list "排新风比例与正压判定" (strcat (hvac:num-str ratio 1) "%"))
    (list "热回收效率与规范校核" (strcat (hvac:num-str eta 0) "% (" (if (>= eta 60.0) "满足>=60%" "偏低") ")"))
    (list "机组机内总阻力估算" (strcat (hvac:num-str dp-tot 0) " Pa"))))
  (if (setq pt (getpoint "\n点选插入新风热回收校核表 [回车跳过]: "))
    (hvac:draw-table pt "新风热回收机组风量与阻力校核表 (GeekLab XFLJ)" '("校核项" "结果") '(26 26) rows "H-TABLE")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 15. PYFQ - GB 51251-2017 防烟分区闭合面积与最大长边强条自动核查
;; ----------------------------------------------------------------------------

(defun c:PYFQ (/ ch lim max-a max-l ss i ent ed pts area-m2 bb dx dy long-m ok lay sc rows pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq ch (cond ((getreal "\n输入建筑空间净高 H(m) <3.6>: ")) (3.6))
        lim (hvac:smoke-zone-limit ch)
        max-a (car lim) max-l (cadr lim))
  (princ (strcat "\n[PYFQ] GB 51251-2017 (H=" (hvac:num-str ch 1) "m): 防烟分区最大面积 <= "
                 (hvac:num-str max-a 0) "m2，最大长边 <= " (hvac:num-str max-l 0) "m"))
  (princ "\n请框选闭合防烟分区多段线 (LWPOLYLINE): ")
  (if (setq ss (ssget '((0 . "LWPOLYLINE"))))
    (progn
      (setq lay (hvac:ensure-layer "GL-AUDIT" 1 "Continuous" 35)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            rows nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent)
              pts (hvac:lwpoly-verts ent))
        (if (and (>= (length pts) 3) (= (logand (if (cdr (assoc 70 ed)) (cdr (assoc 70 ed)) 0) 1) 1))
          (progn
            (setq area-m2 (/ (hvac:poly-area pts) 1000000.0)
                  bb (hvac:ent-bbox ent)
                  dx (/ (- (car (cadr bb)) (car (car bb))) 1000.0)
                  dy (/ (- (cadr (cadr bb)) (cadr (car bb))) 1000.0)
                  long-m (max dx dy)
                  ok (and (<= area-m2 max-a) (<= long-m max-l)))
            (if (not ok) (hvac:make-circle (hvac:poly-centroid pts) (* 6.0 sc) lay nil))
            (setq rows (append rows
              (list (list (strcat "防烟分区" (itoa (1+ (length rows))))
                          (hvac:num-str area-m2 1) (hvac:num-str long-m 1)
                          (if ok "符合规范" "超限(已红圈)")))))
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[PYFQ] 共核查 " (itoa (length rows)) " 个闭合防烟分区。"))
      (if (and rows (setq pt (getpoint "\n点选插入防烟分区核查表 [回车跳过]: ")))
        (hvac:draw-table pt "GB 51251-2017 防烟分区合规核查表 (GeekLab PYFQ)"
          '("分区编号" "实测面积(m2)" "最长边(m)" "核查结论") '(18 16 14 20) rows "H-TABLE")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 16. FDBH - 暖通防火阀/排烟防火阀/电动风阀自动按空间排序编号 + 阀门表
;; ----------------------------------------------------------------------------

(defun c:FDBH (/ pre start-n ss i ent pts-ents ordered lay sc n item cen tag rows pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pre (getstring "\n输入阀门编号前缀 (如 FHF- / PYFHF- / MDF-) <FHF->: "))
  (if (= (hvac:str-trim pre) "") (setq pre "FHF-"))
  (setq start-n (cond ((getint "\n起始编号 <1>: ")) (1)))
  (princ "\n[FDBH] 请框选要自动排序编号的阀门图块 (INSERT): ")
  (if (setq ss (ssget '((0 . "INSERT"))))
    (progn
      (setq pts-ents nil i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i)
              pts-ents (cons (cons ent (hvac:ent-center ent)) pts-ents)
              i (1+ i))
      )
      (setq ordered (hvac:sort-reading-order pts-ents 800.0 "LR")
            lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
            sc (if *hvac-scale* (float *hvac-scale*) 100.0)
            n start-n rows nil)
      (foreach item ordered
        (setq ent (car item) cen (cdr item)
              tag (strcat pre (hvac:zero-pad n 2)))
        (hvac:make-text (list (+ (car cen) (* 2.0 sc)) (+ (cadr cen) (* 2.0 sc)) 0.0)
                        tag (* 2.5 sc) 0.0 lay nil)
        (setq rows (append rows
          (list (list tag (cdr (assoc 2 (entget ent)))
                      (strcat (hvac:num-str (car cen) 0) "," (hvac:num-str (cadr cen) 0)))))
              n (1+ n))
      )
      (princ (strcat "\n[FDBH] 已按阅读顺序自动标注 " (itoa (length rows)) " 个暖通阀门 (" pre (hvac:zero-pad start-n 2) " ~ " pre (hvac:zero-pad (1- n) 2) ")。"))
      (if (setq pt (getpoint "\n点选插入暖通阀门编号清册 [回车跳过]: "))
        (hvac:draw-table pt "暖通防火/控制阀门编号清册 (GeekLab FDBH)"
          '("阀门编号" "块名/类型" "平面坐标") '(16 26 24) rows "H-TABLE")
      )
      (initget "Yes No")
      (if (= (getkword "\n是否导出阀门清册 Excel CSV? [Yes/No] <No>: ") "Yes")
        (if (setq csv-p (getfiled "导出阀门编号清册 (CSV)" "GeekLab_阀门编号清册.csv" "csv" 1))
          (hvac:write-csv csv-p '("阀门编号" "块名/类型" "平面坐标") rows)
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 17. KTSY - 扫描当前图面真实使用的暖通图层与图块，自动生成零多余项图例表
;; ----------------------------------------------------------------------------

(defun c:KTSY (/ ss i ent ed lay bname used-lays used-blks rows pt item)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n[KTSY] 正在扫描当前图纸真实使用的暖通图层与设备图块...")
  (setq ss (ssget "X") used-lays nil used-blks nil i 0)
  (if ss
    (while (< i (sslength ss))
      (setq ent (ssname ss i) ed (entget ent) lay (strcase (cdr (assoc 8 ed))))
      (if (and (= (substr lay 1 2) "H-") (not (member lay used-lays)))
        (setq used-lays (cons lay used-lays))
      )
      (if (= (cdr (assoc 0 ed)) "INSERT")
        (progn
          (setq bname (cdr (assoc 2 ed)))
          (if (and bname (/= (substr bname 1 1) "*") (not (member bname used-blks)))
            (setq used-blks (cons bname used-blks))
          )
        )
      )
      (setq i (1+ i))
    )
  )
  (setq rows nil)
  (foreach item (reverse used-lays)
    (setq rows (append rows (list (list "专业图层" item "按当前图面线型颜色示出"))))
  )
  (foreach item (reverse used-blks)
    (setq rows (append rows (list (list "设备图块" item "按当前平面实绘符号"))))
  )
  (if (null rows)
    (princ "\n[KTSY] 当前图纸未检测到 H-* 专业图层或自定义图块。")
    (progn
      (princ (strcat "\n[KTSY] 识别到 " (itoa (length used-lays)) " 个专业图层、" (itoa (length used-blks)) " 种图块，零多余项。"))
      (if (setq pt (getpoint "\n点选插入智能图例表 [回车跳过]: "))
        (hvac:draw-table pt "暖通施工图图例表 (自动扫描零多余项 - GeekLab KTSY)"
          '("类别" "图元/图层标识" "说明") '(14 28 30) rows "H-TABLE")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 18. GCTZ - 暖通专业向建筑/结构/电气三专业一键生成提资汇总表 + CSV
;; ----------------------------------------------------------------------------

(defun c:GCTZ (/ proj p-ch p-fan p-pump wt-ch area-rm rows pt csv-p)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n--- GeekLab 暖通向建筑/结构/电气三专业提资汇总表 (GCTZ) ---")
  (setq proj (getstring T "\n工程名称 <本项目暖通工程>: "))
  (if (= (hvac:str-trim proj) "") (setq proj "本项目暖通工程"))
  (setq p-ch (cond ((getreal "\n制冷/热泵主机总用电功率 (kW) <450>: ")) (450.0))
        p-pump (cond ((getreal "\n空调水泵总用电功率 (kW) <95>: ")) (95.0))
        p-fan (cond ((getreal "\n防排烟及平时风机总功率 (kW, 消防一级负荷) <110>: ")) (110.0))
        wt-ch (cond ((getreal "\n最大单台设备运行重量 (t, 供结构核算楼板荷载) <8.5>: ")) (8.5))
        area-rm (cond ((getreal "\n主要机房净面积需求 (m2, 供建筑预留) <180>: ")) (180.0)))
  (setq rows (list
    (list "建筑专业" "机房面积与净高" (strcat "冷热源/空调机房约 " (hvac:num-str area-rm 0) "m2，净高>=4.5m，设检修门与排水沟"))
    (list "建筑专业" "防火与风井"     "防排烟风井内壁抹灰封堵；穿防火墙设70C/280C防火阀与防火封堵")
    (list "结构专业" "设备静动荷载"   (strcat "最大单台运行重 " (hvac:num-str wt-ch 1) "t (动载系数1.2)，设C20素混凝土基础"))
    (list "结构专业" "吊装与留洞"     "楼板/梁穿管按 FGLD 留洞图施工；DN>=100 与大风管荷载按 1.5kN/点复核")
    (list "电气专业" "普通空调配电"   (strcat "主机 " (hvac:num-str p-ch 1) "kW + 水泵 " (hvac:num-str p-pump 1) "kW = " (hvac:num-str (+ p-ch p-pump) 1) "kW (380V)"))
    (list "电气专业" "消防防排烟配电" (strcat "防排烟风机合计 " (hvac:num-str p-fan 1) "kW (双电源末端切换 + 280C 联动停机)"))))
  (if (setq pt (getpoint "\n点选插入暖通三专业提资汇总表 [回车跳过]: "))
    (hvac:draw-table pt (strcat proj " - 暖通专业条件提资单 (GeekLab GCTZ)")
      '("接收专业" "提资类别" "技术条件与控制指标") '(14 20 56) rows "H-TABLE")
  )
  (initget "Yes No")
  (if (= (getkword "\n是否导出三专业提资表 Excel CSV? [Yes/No] <No>: ") "Yes")
    (if (setq csv-p (getfiled "导出三专业提资表 (CSV)" "GeekLab_暖通三专业提资表.csv" "csv" 1))
      (hvac:write-csv csv-p '("接收专业" "提资类别" "技术条件与控制指标") rows)
    )
  )
  (hvac:end-cmd)
)

(princ)
