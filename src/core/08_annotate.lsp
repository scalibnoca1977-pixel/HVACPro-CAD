;;; ============================================================================
;;; HVACPro - 08_annotate.lsp
;;; 暖通空调专业智能标注与排版模块 (8个核心命令)
;;; 命令: FDBZ, SGBZ, FJBZ, FKBZ, BGBZ, FLJT, SBBH, BZDQ
;;; ============================================================================

;; 通用折线引出标注绘制器 (点 -> 拐点 -> 水平托线 -> 文字，自适应 UTF-8/GBK 字宽)
(defun hvac:draw-leader-note (p1 p2 text-str lay / th dir len p3 txt-pt align)
  (hvac:ensure-layer lay 7 "Continuous" 18)
  (setq th (hvac:th))
  (setq dir (if (>= (car p2) (car p1)) 1.0 -1.0))
  (setq len (max (* 6.5 th) (* 0.72 (hvac:str-display-width text-str) th)))
  (setq p3 (list (+ (car p2) (* dir len)) (cadr p2) 0.0))
  ;; 起点小圆点 + 折线引线
  (hvac:make-circle p1 (* 0.22 th) lay nil)
  (hvac:make-lwpoly (list p1 p2 p3) nil lay 0.0 nil)
  (setq txt-pt (list (+ (car p2) (* dir (* 0.35 th))) (+ (cadr p2) (* 0.35 th)) 0.0))
  (setq align (if (> dir 0.0) "L" "R"))
  (hvac:make-text txt-pt text-str th 0.0 lay align nil)
)

;; ----------------------------------------------------------------------------
;; 命令 38: FDBZ - 风管智能引出标注 (自动读取 XDATA 规格/系统/标高/风量)
;; ----------------------------------------------------------------------------

(defun c:FDBZ (/ pick ent xd p1 p2 sys shape w h el q lbl)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (while (setq pick (entsel "\n点选风管中心线进行标注 [回车结束]: "))
    (setq ent (car pick) p1 (hvac:3d0 (cadr pick)))
    (setq xd (hvac:xdata-get ent))
    (if (and xd (= (hvac:alist-get "TYPE" xd "") "DUCT"))
      (progn
        (setq sys   (hvac:alist-get "SYS" xd "SF")
              shape (hvac:alist-get "SHAPE" xd "RECT")
              w     (hvac:alist-get "W" xd "800")
              h     (hvac:alist-get "H" xd "400")
              el    (hvac:alist-get "EL" xd "3.20")
              q     (hvac:alist-get "Q" xd "0"))
        (setq lbl
          (strcat sys " "
                  (if (= shape "ROUND") (strcat "%%c" w) (strcat w "x" h))
                  " H+" el
                  (if (> (atoi q) 0) (strcat " L=" q) "")))
      )
      ;; 若点选非本插件生成的普通线条，允许快捷套用当前默认风管规格标注
      (setq lbl (strcat *hvac-duct-sys* " " (itoa (fix *hvac-duct-w*)) "x"
                        (itoa (fix *hvac-duct-h*)) " H+" (hvac:num-str *hvac-duct-el* 2)))
    )
    (setq p2 (getpoint p1 (strcat "\n指定引出文字位置 (" lbl "): ")))
    (if p2
      (hvac:draw-leader-note p1 (hvac:3d0 p2) lbl "H-ANNO")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 39: SGBZ - 水管管径/标高/坡度标注 (支持单管标注与坡度箭头标注)
;; ----------------------------------------------------------------------------

(defun c:SGBZ (/ mode pick ent xd p1 p2 sys dn el slope lbl ang mid-pt th a1 a2)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Pipe Slope")
  (setq mode (getkword "\n水管标注类型 [管径标高引注(Pipe)/管道坡度箭头标注(Slope)] <Pipe>: "))
  (if (null mode) (setq mode "Pipe"))
  (if (= mode "Slope")
    (progn
      (setq slope (getstring "\n输入坡度值(如 0.002 / 0.003 / 0.01) <0.003>: "))
      (if (= slope "") (setq slope "0.003"))
      (setq p1 (getpoint "\n指定坡向起点(高点): "))
      (if p1 (setq p2 (getpoint p1 "\n指定坡向终点(低点): ")))
      (if (and p1 p2)
        (progn
          (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
          (setq ang (angle p1 p2) th (hvac:th))
          (setq mid-pt (hvac:midpt p1 p2))
          ;; 坡度指向箭头线
          (setq a1 (polar mid-pt (+ ang *hvac-pi*) (* 2.5 th))
                a2 (polar mid-pt ang (* 2.5 th)))
          (hvac:make-line a1 a2 "H-ANNO" nil)
          (hvac:make-line a2 (polar a2 (+ ang (* 0.85 *hvac-pi*)) (* 1.1 th)) "H-ANNO" nil)
          (hvac:make-text (polar mid-pt (+ (hvac:readable-ang ang) (* 0.5 *hvac-pi*)) (* 0.5 th))
                          (strcat "i=" slope) (* 0.85 th) (hvac:readable-ang ang) "H-ANNO" "C" nil)
          (princ "\n[SGBZ] 管道坡度标注完成。")
        )
      )
    )
    (while (setq pick (entsel "\n点选水管进行管径/标高标注 [回车结束]: "))
      (setq ent (car pick) p1 (hvac:3d0 (cadr pick)))
      (setq xd (hvac:xdata-get ent))
      (if (and xd (= (hvac:alist-get "TYPE" xd "") "PIPE"))
        (progn
          (setq sys (hvac:alist-get "SYS" xd "LDG")
                dn  (hvac:alist-get "DN" xd "50")
                el  (hvac:alist-get "EL" xd "3.10"))
          (setq lbl (strcat sys " DN" dn " H+" el))
        )
        (setq lbl (strcat *hvac-pipe-sys* " DN" (itoa *hvac-pipe-dn*)
                          " H+" (hvac:num-str *hvac-pipe-el* 2)))
      )
      (setq p2 (getpoint p1 (strcat "\n指定引出位置 (" lbl "): ")))
      (if p2
        (hvac:draw-leader-note p1 (hvac:3d0 p2) lbl "H-ANNO")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 40: FJBZ - 房间面积、换气次数、排风/补风量批量标注 (对标董师傅设计助手)
;; ----------------------------------------------------------------------------

(defun c:FJBZ (/ rname h ach mk-ratio ss i ent pts area cen q-ex q-mk lbl cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq rname (getstring T "\n房间名称(如 变电所/水泵房/卫生间/库房) <设备用房>: "))
  (if (= rname "") (setq rname "设备用房"))
  (setq h (cond ((getreal "\n房间层高/计算净高(m) <3.6>: ")) (3.6)))
  (setq ach (cond ((getreal "\n排风换气次数(次/h, 车库6/变电所8/卫生间12) <6.0>: ")) (6.0)))
  (setq mk-ratio (cond ((getreal "\n补风比例(0.8~0.9, 输入0则不标补风) <0.85>: ")) (0.85)))
  (princ "\n请框选一个或多个闭合房间多段线 (LWPOLYLINE): ")
  (setq ss (ssget '((0 . "LWPOLYLINE"))))
  (if ss
    (progn
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) pts (hvac:lwpoly-verts ent))
        (if (>= (length pts) 3)
          (progn
            (setq area (/ (hvac:poly-area pts) 1000000.0))
            (setq cen (hvac:poly-centroid pts))
            (setq q-ex (* area h ach))
            (setq q-mk (* q-ex mk-ratio))
            (setq lbl (strcat rname " A=" (hvac:num-str area 1) "m2\\P排风:"
                              (itoa (hvac:round q-ex)) "m3/h (" (hvac:num-str ach 1) "次/h)"
                              (if (> mk-ratio 0.0)
                                (strcat "\\P补风:" (itoa (hvac:round q-mk)) "m3/h")
                                "")))
            (hvac:make-mtext cen lbl (* 0.85 (hvac:th)) (* 36.0 (hvac:th)) "H-ANNO" 5 nil)
            (setq cnt (1+ cnt))
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[FJBZ] 已完成 " (itoa cnt) " 个房间的通风参数批量计算与标注。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 41: FKBZ - 风口与设备规格自动识别引出标注
;; ----------------------------------------------------------------------------

(defun c:FKBZ (/ pick ent xd p1 p2 etype sub w h q name spec lbl)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (while (setq pick (entsel "\n点选风口/风阀/设备图元进行引出标注 [回车结束]: "))
    (setq ent (car pick) p1 (hvac:3d0 (cadr pick)))
    (setq xd (hvac:xdata-get ent))
    (setq etype (if xd (hvac:alist-get "TYPE" xd "") ""))
    (cond
      ((= etype "DIFF")
       (setq sub (hvac:alist-get "SUB" xd "风口")
             w   (hvac:alist-get "W" xd "400")
             h   (hvac:alist-get "H" xd "400")
             q   (hvac:alist-get "Q" xd "500"))
       (setq lbl (strcat sub " " w "x" h " L=" q "m3/h"))
      )
      ((= etype "EQUIP")
       (setq name (hvac:alist-get "NAME" xd "设备")
             spec (hvac:alist-get "SPEC" xd ""))
       (setq lbl (if (> (strlen spec) 0) (strcat name " " spec) name))
      )
      ((member etype '("DVALVE" "WVALVE"))
       (setq name (hvac:alist-get "NAME" xd (hvac:alist-get "SUB" xd "阀"))
             w    (hvac:alist-get "W" xd (hvac:alist-get "DN" xd "")))
       (setq lbl (strcat name " " w))
      )
      (T (setq lbl (getstring T "\n未识别到XDATA，请输入手动标注文字: ")))
    )
    (if (and lbl (> (strlen lbl) 0))
      (if (setq p2 (getpoint p1 (strcat "\n指定引出位置 (" lbl "): ")))
        (hvac:draw-leader-note p1 (hvac:3d0 p2) lbl "H-ANNO")
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 42: BGBZ - 国标标高符号绘制与批量升降标高 (支持独立标高及风管/水管标注内 H+标高!)
;; ----------------------------------------------------------------------------

(defun hvac:shift-elev-in-str (txt dz / pos i len c num-s end-i pre suf dec el new-num)
  ;; 在任意标注字符串 (如 "H+3.200" 或 "SF 800x400 H+3.20 L=5000") 中精准定位并升降标高数值
  (setq pos (or (hvac:str-pos "H+" txt) (hvac:str-pos "H-" txt)
                (hvac:str-pos "h+" txt) (hvac:str-pos "h-" txt)
                (hvac:str-pos "+" txt)  (hvac:str-pos "-" txt)))
  (if (null pos)
    nil
    (progn
      ;; 若命中 "H+"/"H-" 则符号位在 pos+1
      (if (member (substr txt pos 1) '("H" "h"))
        (setq pos (1+ pos))
      )
      (setq len (strlen txt) i (1+ pos) end-i pos)
      (while (<= i len)
        (setq c (substr txt i 1))
        (if (or (and (>= (ascii c) 48) (<= (ascii c) 57)) (= c "."))
          (setq end-i i i (1+ i))
          (setq i (+ len 1))
        )
      )
      (setq num-s (substr txt pos (1+ (- end-i pos))))
      (if (and (> end-i pos) (hvac:str-is-num-p num-s))
        (progn
          (setq pre (substr txt 1 (1- pos))
                suf (if (< end-i len) (substr txt (1+ end-i)) ""))
          ;; 保留原小数位数 (2位或3位)
          (setq dec (if (hvac:str-pos "." num-s)
                      (min 3 (max 2 (- (strlen num-s) (hvac:str-pos "." num-s))))
                      2))
          (setq el (+ (atof num-s) dz))
          (setq new-num (strcat (if (>= el 0.0) "+" "") (hvac:num-str el dec)))
          (strcat pre new-num suf)
        )
        nil
      )
    )
  )
)

(defun c:BGBZ (/ mode el prefix pt th lay s dz ss i ent ed txt new-txt cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Draw Shift")
  (setq mode (getkword "\n标高工具 [绘制标高符号(Draw)/批量升降已有标高文字(Shift)] <Draw>: "))
  (if (null mode) (setq mode "Draw"))
  (setq lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
  (if (= mode "Draw")
    (progn
      (setq prefix (getstring "\n标高前缀(如 H/底/顶, 输入None仅数字) <H>: "))
      (cond
        ((= prefix "") (setq prefix "H"))
        ((= (strcase prefix) "NONE") (setq prefix ""))
      )
      (setq el (cond ((getreal (strcat "\n标高数值(m) <" (hvac:num-str *hvac-duct-el* 3) ">: "))) (*hvac-duct-el*)))
      (setq th (hvac:th) s (* 1.1 th))
      (while (setq pt (getpoint "\n指定标高尖点位置 [回车结束]: "))
        (setq pt (hvac:3d0 pt))
        (hvac:make-lwpoly
          (list pt
                (list (- (car pt) s) (+ (cadr pt) s) 0.0)
                (list (+ (car pt) s) (+ (cadr pt) s) 0.0))
          T lay 0.0 nil)
        (hvac:make-line (list (+ (car pt) s) (+ (cadr pt) s) 0.0)
                        (list (+ (car pt) (* 6.0 s)) (+ (cadr pt) s) 0.0) lay nil)
        (hvac:make-text (list (+ (car pt) (* 1.3 s)) (+ (cadr pt) (* 1.35 s)) 0.0)
                        (strcat prefix (if (>= el 0.0) "+" "") (hvac:num-str el 3))
                        (* 0.9 th) 0.0 lay "L" nil)
      )
    )
    (progn
      (setq dz (cond ((getreal "\n输入标高调整增量(m, 上升正数如 0.3, 下降负数如 -0.2) <0.3>: ")) (0.3)))
      (princ "\n请选择要批量升降标高的文字 (支持 TEXT/MTEXT 及风管/水管标注内 H+3.20): ")
      (setq ss (ssget '((0 . "TEXT,MTEXT"))))
      (if ss
        (progn
          (setq i 0 cnt 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) ed (entget ent) txt (cdr (assoc 1 ed)))
            (setq new-txt (hvac:shift-elev-in-str txt dz))
            (if new-txt
              (progn
                (entmod (subst (cons 1 new-txt) (assoc 1 ed) ed))
                (setq cnt (1+ cnt))
              )
            )
            (setq i (1+ i))
          )
          (princ (strcat "\n[BGBZ] 已批量更新 " (itoa cnt) " 处标高文字 (增量 "
                         (if (>= dz 0.0) "+" "") (hvac:num-str dz 3) "m)。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 43: FLJT - 气流 / 水流方向箭头绘制
;; ----------------------------------------------------------------------------

(defun c:FLJT (/ p1 p2 ang lay th len hw tip tail p-l p-r)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
  (setq th (hvac:th) len (* 3.5 th) hw (* 0.55 th))
  (while (setq p1 (getpoint "\n指定流向箭头起点 [回车结束]: "))
    (setq p2 (getpoint p1 "\n指定流动方向: "))
    (if p2
      (progn
        (setq p1 (hvac:3d0 p1) ang (angle p1 p2))
        (setq tail p1 tip (polar p1 ang len))
        (hvac:make-line tail tip lay nil)
        (setq p-l (polar (polar tip (+ ang *hvac-pi*) (* 1.3 th)) (+ ang (* 0.5 *hvac-pi*)) hw)
              p-r (polar (polar tip (+ ang *hvac-pi*) (* 1.3 th)) (- ang (* 0.5 *hvac-pi*)) hw))
        (hvac:make-solid tip p-l p-r p-r lay nil)
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 44: SBBH - 设备 / 风口 / 阀门自动递增编号标注
;; ----------------------------------------------------------------------------

(defun c:SBBH (/ pre start-n pt lay th tag num-str)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq pre (getstring (strcat "\n输入编号前缀(如 FCU-1F- / AHU- / PYF-) <" *hvac-tag-prefix* ">: ")))
  (if (> (strlen pre) 0) (setq *hvac-tag-prefix* pre))
  (setq start-n (getint (strcat "\n起始序号 <" (itoa *hvac-tag-num*) ">: ")))
  (if (and start-n (>= start-n 1)) (setq *hvac-tag-num* start-n))
  (setq lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18) th (hvac:th))
  (while (setq pt (getpoint (strcat "\n点选编号 " *hvac-tag-prefix*
                                    (if (< *hvac-tag-num* 10) "0" "") (itoa *hvac-tag-num*)
                                    " 插入点 [回车结束]: ")))
    (setq num-str (strcat (if (< *hvac-tag-num* 10) "0" "") (itoa *hvac-tag-num*)))
    (setq tag (strcat *hvac-tag-prefix* num-str))
    (hvac:make-text (hvac:3d0 pt) tag (* 0.9 th) 0.0 lay "MC"
      (list '("TYPE" . "TAG") (cons "TAG" tag)))
    (setq *hvac-tag-num* (1+ *hvac-tag-num*))
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 45: BZDQ - 施工图文字标注一键对齐整理 (彻底修复 MTEXT 组码11方向向量保护)
;; ----------------------------------------------------------------------------

(defun hvac:move-text-xy (ed new-x new-y / etype p10 p11 h72 v73)
  (setq etype (cdr (assoc 0 ed)) p10 (cdr (assoc 10 ed)))
  (setq ed (subst (list 10 (if new-x new-x (car p10)) (if new-y new-y (cadr p10)) 0.0) (assoc 10 ed) ed))
  ;; 仅对非左对齐的 TEXT 同步修改对齐点组码 11; MTEXT 的组码 11 是旋转方向向量，严禁篡改!
  (if (and (= etype "TEXT") (assoc 11 ed))
    (progn
      (setq h72 (if (assoc 72 ed) (cdr (assoc 72 ed)) 0)
            v73 (if (assoc 73 ed) (cdr (assoc 73 ed)) 0))
      (if (or (/= h72 0) (/= v73 0))
        (progn
          (setq p11 (cdr (assoc 11 ed)))
          (setq ed (subst (list 11 (if new-x new-x (car p11)) (if new-y new-y (cadr p11)) 0.0) (assoc 11 ed) ed))
        )
      )
    )
  )
  ed
)

(defun c:BZDQ (/ mode ss ref-pt i ent ed p10 new-x new-y items dy sorted item s cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Left DistV Top")
  (setq mode (getkword "\n对齐方式 [竖向X对齐(Left)/竖向等间距排布(DistV)/水平Y对齐(Top)] <Left>: "))
  (if (null mode) (setq mode "Left"))
  (princ "\n请选择要整理的文字标注 (TEXT / MTEXT): ")
  (setq ss (ssget '((0 . "TEXT,MTEXT"))))
  (if ss
    (progn
      (cond
        ((= mode "Left")
         (setq ref-pt (getpoint "\n指定对齐参考基准点 (取其 X 坐标): "))
         (if ref-pt
           (progn
             (setq new-x (car ref-pt) i 0 cnt 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) ed (entget ent))
               (entmod (hvac:move-text-xy ed new-x nil))
               (setq i (1+ i) cnt (1+ cnt))
             )
             (princ (strcat "\n[BZDQ] 已竖向对齐 " (itoa cnt) " 条文字标注。"))
           )
         )
        )
        ((= mode "Top")
         (setq ref-pt (getpoint "\n指定水平对齐参考点 (取其 Y 坐标): "))
         (if ref-pt
           (progn
             (setq new-y (cadr ref-pt) i 0 cnt 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) ed (entget ent))
               (entmod (hvac:move-text-xy ed nil new-y))
               (setq i (1+ i) cnt (1+ cnt))
             )
             (princ (strcat "\n[BZDQ] 已水平对齐 " (itoa cnt) " 条文字标注。"))
           )
         )
        )
        ((= mode "DistV")
         (setq ref-pt (getpoint "\n指定最顶部文字对齐起点: "))
         (setq dy (cond ((getreal (strcat "\n行间距(mm) <" (itoa (fix (* 1.8 (hvac:th)))) ">: ")))
                        (* 1.8 (hvac:th))))
         (if ref-pt
           (progn
             (setq items nil i 0)
             (while (< i (sslength ss))
               (setq ent (ssname ss i) p10 (cdr (assoc 10 (entget ent))))
               (setq items (cons (cons (cadr p10) ent) items))
               (setq i (1+ i))
             )
             (setq sorted nil)
             (foreach item items
               (setq cnt nil new-x nil)
               (foreach s sorted
                 (if (and (null cnt) (> (car item) (car s)))
                   (progn (setq new-x (cons item new-x)) (setq cnt T))
                 )
                 (setq new-x (cons s new-x))
               )
               (if (null cnt) (setq new-x (cons item new-x)))
               (setq sorted (reverse new-x))
             )
             (setq i 0)
             (foreach item sorted
               (setq ent (cdr item) ed (entget ent))
               (setq new-y (- (cadr ref-pt) (* i dy)))
               (entmod (hvac:move-text-xy ed (car ref-pt) new-y))
               (setq i (1+ i))
             )
             (princ (strcat "\n[BZDQ] 已将 " (itoa i) " 条标注文字按间距 " (itoa (fix dy)) "mm 整齐排布。"))
           )
         )
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 45B (新增): GXBZ - 管线综合净高与梁底净空快速校核标注
;; ----------------------------------------------------------------------------

(defun c:GXBZ (/ flr-h beam-h duct-h ins-mm gap-mm req-h beam-bot duct-bot duct-cen ok lay pt lbl)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq flr-h  (cond ((getreal "\n本层结构层高 H(m, 如车库3.8/办公4.2) <3.90>: ")) (3.90)))
  (setq beam-h (cond ((getreal "\n结构主梁高 Hb(m, 含板厚) <0.75>: ")) (0.75)))
  (setq duct-h (cond ((getreal (strcat "\n风管/管道高度(mm) <" (itoa (fix *hvac-duct-h*)) ">: "))) (*hvac-duct-h*)))
  (setq ins-mm (cond ((getreal "\n单侧保温+支吊架占高(mm, 不保温取60/保温取100) <80>: ")) (80.0)))
  (setq gap-mm (cond ((getreal "\n梁底至管顶施工间隙(mm) <80>: ")) (80.0)))
  (setq req-h  (cond ((getreal "\n建筑要求最小净高(m, 车库2.20/办公吊顶2.60) <2.20>: ")) (2.20)))
  (setq beam-bot (- flr-h beam-h))
  (setq duct-bot (- beam-bot (/ (+ gap-mm duct-h (* 2.0 ins-mm)) 1000.0)))
  (setq duct-cen (+ duct-bot (/ (+ duct-h (* 2.0 ins-mm)) 2000.0)))
  (setq ok (>= duct-bot req-h))
  (princ (strcat "\n[GXBZ 管综净高校核] 梁底=" (hvac:num-str beam-bot 2) "m | 管中心="
                 (hvac:num-str duct-cen 2) "m | 管底净高=" (hvac:num-str duct-bot 2)
                 "m (要求>=" (hvac:num-str req-h 2) "m) -> "
                 (if ok "【净高合格】" "【净高不足! 请改扁风管或梁上穿洞】")))
  (if (setq pt (getpoint "\n点选标注管综净高校核结果位置 [回车跳过]: "))
    (progn
      (setq lay (if ok
                  (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
                  (hvac:ensure-layer "H-AUDIT" 1 "Continuous" 30)))
      (setq lbl (strcat "梁底+" (hvac:num-str beam-bot 2)
                        "m\\P管中+" (hvac:num-str duct-cen 2)
                        "m 管底净高" (hvac:num-str duct-bot 2) "m"
                        (if ok " [OK]" " [净高不足!]")))
      (hvac:make-mtext (hvac:3d0 pt) lbl (* 0.85 (hvac:th)) (* 36.0 (hvac:th)) lay 5 nil)
    )
  )
  (hvac:end-cmd)
)

(princ)
