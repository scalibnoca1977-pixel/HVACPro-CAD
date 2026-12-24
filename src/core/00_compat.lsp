;;; ============================================================================
;;; HVACPro - 00_compat.lsp
;;; 全版本兼容层、纯 AutoLISP 工具库、原生 DXF 实体创建引擎、XDATA 引擎与表格/CSV 导出
;;; 零 ActiveX/COM 依赖，支持 AutoCAD 2004-2027+、AutoCAD LT 2024+、中望CAD、浩辰CAD
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. 全局状态与错误保护 / UNDO 事务
;; ----------------------------------------------------------------------------

(setq *hvac-appid* "HVACPRO")
(setq *hvac-old-err* nil)
(setq *hvac-saved-vars* nil)
(setq *hvac-undo-active* nil)

(defun hvac:save-sysvars (/ vars res v)
  (setq vars '("CMDECHO" "OSMODE" "CLAYER" "ORTHOMODE" "DIMZIN" "CECOLOR" "CELTYPE"))
  (setq res nil)
  (foreach v vars
    (if (getvar v)
      (setq res (cons (cons v (getvar v)) res))
    )
  )
  res
)

(defun hvac:restore-sysvars (saved / pair)
  (foreach pair saved
    (if (and (car pair) (cdr pair))
      (if (/= (car pair) "CLAYER")
        (setvar (car pair) (cdr pair))
        (if (tblsearch "LAYER" (cdr pair))
          (setvar "CLAYER" (cdr pair))
        )
      )
    )
  )
)

(defun hvac:undo-begin ()
  (if (not *hvac-undo-active*)
    (progn
      (setvar "CMDECHO" 0)
      (if (and command-s (= (type command-s) 'SUBR))
        (command-s "_.UNDO" "_BE")
        (command "_.UNDO" "_BE")
      )
      (setq *hvac-undo-active* T)
    )
  )
)

(defun hvac:undo-end ()
  (if *hvac-undo-active*
    (progn
      (setvar "CMDECHO" 0)
      (if (and command-s (= (type command-s) 'SUBR))
        (command-s "_.UNDO" "_E")
        (command "_.UNDO" "_E")
      )
      (setq *hvac-undo-active* nil)
    )
  )
)

(defun hvac:error-handler (msg)
  (if (and msg (not (member msg '("Function cancelled" "quit / exit abort" "函数已取消" "退出/放弃"))))
    (princ (strcat "\n[GeekLab 暖通社 错误] " msg))
  )
  (hvac:undo-end)
  (if *hvac-saved-vars*
    (progn
      (hvac:restore-sysvars *hvac-saved-vars*)
      (setq *hvac-saved-vars* nil)
    )
  )
  (if *hvac-old-err*
    (progn
      (setq *error* *hvac-old-err*)
      (setq *hvac-old-err* nil)
    )
  )
  (princ)
)

(defun hvac:osnap-off ()
  (setq *hvac-tmp-osmode* (getvar "OSMODE"))
  (if *hvac-tmp-osmode* (setvar "OSMODE" 0))
)

(defun hvac:osnap-restore ()
  (if *hvac-tmp-osmode*
    (progn
      (setvar "OSMODE" *hvac-tmp-osmode*)
      (setq *hvac-tmp-osmode* nil)
    )
  )
)

(defun hvac:begin-cmd ()
  (setq *hvac-old-err* *error*)
  (setq *error* hvac:error-handler)
  (setq *hvac-saved-vars* (hvac:save-sysvars))
  (setvar "CMDECHO" 0)
  (setvar "DIMZIN" 8)
  (regapp *hvac-appid*)
  (hvac:undo-begin)
)

(defun hvac:end-cmd ()
  (hvac:undo-end)
  (if *hvac-saved-vars*
    (progn
      (hvac:restore-sysvars *hvac-saved-vars*)
      (setq *hvac-saved-vars* nil)
    )
  )
  (if *hvac-old-err*
    (progn
      (setq *error* *hvac-old-err*)
      (setq *hvac-old-err* nil)
    )
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 2. 纯 AutoLISP 数学工具库
;; ----------------------------------------------------------------------------

(setq *hvac-pi* 3.141592653589793)

(defun hvac:deg2rad (deg)
  (* (float deg) (/ *hvac-pi* 180.0))
)

(defun hvac:rad2deg (rad)
  (* (float rad) (/ 180.0 *hvac-pi*))
)

(defun hvac:tan (rad)
  (/ (sin rad) (cos rad))
)

(defun hvac:log10 (x)
  (/ (log (float x)) (log 10.0))
)

(defun hvac:round (x / f)
  (setq f (float x))
  (if (>= f 0.0)
    (fix (+ f 0.5))
    (fix (- f 0.5))
  )
)

(defun hvac:ceil (x / i)
  (setq i (fix x))
  (if (> (float x) (float i)) (1+ i) i)
)

(defun hvac:floor (x / i)
  (setq i (fix x))
  (if (< (float x) (float i)) (1- i) i)
)

(defun hvac:round-to (x dec / p)
  (setq p (expt 10.0 dec))
  (/ (float (hvac:round (* (float x) p))) p)
)

(defun hvac:clamp (val lo hi)
  (cond
    ((< val lo) lo)
    ((> val hi) hi)
    (T val)
  )
)

(defun hvac:num-str (x dec)
  (rtos (float x) 2 dec)
)

(defun hvac:2d (pt)
  (list (float (car pt)) (float (cadr pt)))
)

(defun hvac:3d0 (pt)
  (list (float (car pt)) (float (cadr pt)) 0.0)
)

(defun hvac:midpt (p1 p2)
  (list
    (* 0.5 (+ (car p1) (car p2)))
    (* 0.5 (+ (cadr p1) (cadr p2)))
    0.0
  )
)

(defun hvac:norm-ang (ang / two-pi a)
  (setq two-pi (* 2.0 *hvac-pi*))
  (setq a (rem ang two-pi))
  (if (< a 0.0) (setq a (+ a two-pi)))
  a
)

(defun hvac:readable-ang (ang / a)
  ;; 将文字旋转角度规范到 [-pi/2, pi/2]，避免图纸文字倒置
  (setq a (hvac:norm-ang ang))
  (if (and (> a (* 0.5 *hvac-pi*)) (<= a (* 1.5 *hvac-pi*)))
    (setq a (- a *hvac-pi*))
  )
  (hvac:norm-ang a)
)

;; ----------------------------------------------------------------------------
;; 3. 纯 AutoLISP 字符串与列表工具库 (不依赖 vl-string-*)
;; ----------------------------------------------------------------------------

(defun hvac:str-trim (s / i j len c)
  (if (or (null s) (= (strlen s) 0))
    ""
    (progn
      (setq len (strlen s) i 1 j len)
      (while (and (<= i len) (member (substr s i 1) '(" " "\t" "\r" "\n")))
        (setq i (1+ i))
      )
      (while (and (>= j i) (member (substr s j 1) '(" " "\t" "\r" "\n")))
        (setq j (1- j))
      )
      (if (> i j) "" (substr s i (1+ (- j i))))
    )
  )
)

(defun hvac:str-split (str delim / pos len dlen res cur)
  (if (or (null str) (= str ""))
    nil
    (progn
      (setq res nil cur "" len (strlen str) dlen (strlen delim) pos 1)
      (while (<= pos len)
        (if (= (substr str pos dlen) delim)
          (progn
            (setq res (cons cur res))
            (setq cur "")
            (setq pos (+ pos dlen))
          )
          (progn
            (setq cur (strcat cur (substr str pos 1)))
            (setq pos (1+ pos))
          )
        )
      )
      (setq res (cons cur res))
      (reverse res)
    )
  )
)

(defun hvac:str-join (lst delim / res first item)
  (setq res "" first T)
  (foreach item lst
    (if first
      (progn (setq res item) (setq first nil))
      (setq res (strcat res delim item))
    )
  )
  res
)

(defun hvac:str-pos (sub str / i slen len found)
  (setq slen (strlen sub) len (strlen str) i 1 found nil)
  (if (and (> slen 0) (<= slen len))
    (while (and (not found) (<= i (1+ (- len slen))))
      (if (= (substr str i slen) sub)
        (setq found i)
        (setq i (1+ i))
      )
    )
  )
  found
)

(defun hvac:str-replace (old new str / pos slen res cur)
  (if (or (null str) (= old ""))
    str
    (progn
      (setq res "" cur str slen (strlen old))
      (while (setq pos (hvac:str-pos old cur))
        (setq res (strcat res (substr cur 1 (1- pos)) new))
        (setq cur (substr cur (+ pos slen)))
      )
      (strcat res cur)
    )
  )
)

(defun hvac:str-pad-right (str width / s)
  (setq s str)
  (while (< (strlen s) width)
    (setq s (strcat s " "))
  )
  s
)

(defun hvac:str-is-num-p (s / trimmed i len c dot-cnt ok)
  (setq trimmed (hvac:str-trim s))
  (setq len (strlen trimmed))
  (if (= len 0)
    nil
    (progn
      (setq i 1 dot-cnt 0 ok T)
      (if (member (substr trimmed 1 1) '("+" "-"))
        (setq i 2)
      )
      (if (> i len) (setq ok nil))
      (while (and ok (<= i len))
        (setq c (substr trimmed i 1))
        (cond
          ((and (>= (ascii c) 48) (<= (ascii c) 57)) nil)
          ((= c ".") (setq dot-cnt (1+ dot-cnt)) (if (> dot-cnt 1) (setq ok nil)))
          (T (setq ok nil))
        )
        (setq i (1+ i))
      )
      ok
    )
  )
)

(defun hvac:list-unique (lst / res item)
  (setq res nil)
  (foreach item lst
    (if (not (member item res))
      (setq res (cons item res))
    )
  )
  (reverse res)
)

(defun hvac:alist-set (key val alist / found res pair)
  (setq found nil res nil)
  (foreach pair alist
    (if (= (car pair) key)
      (progn (setq res (cons (cons key val) res)) (setq found T))
      (setq res (cons pair res))
    )
  )
  (if (not found) (setq res (cons (cons key val) res)))
  (reverse res)
)

(defun hvac:alist-get (key alist default / pair)
  (if (setq pair (assoc key alist))
    (cdr pair)
    default
  )
)

(defun hvac:sort-strings (lst / res item inserted out)
  ;; 纯 LISP 插入排序，兼容所有无 vl-sort 环境
  (setq res nil)
  (foreach item lst
    (setq inserted nil out nil)
    (foreach x res
      (if (and (not inserted) (< item x))
        (progn
          (setq out (cons item out))
          (setq inserted T)
        )
      )
      (setq out (cons x out))
    )
    (if (not inserted) (setq out (cons item out)))
    (setq res (reverse out))
  )
  res
)

;; ----------------------------------------------------------------------------
;; 4. 图层、线型、文字样式管理 (纯 entmake 实现，零 command 依赖)
;; ----------------------------------------------------------------------------

(defun hvac:ensure-linetype (ltname / )
  (if (or (= (strcase ltname) "CONTINUOUS") (tblsearch "LTYPE" ltname))
    T
    (progn
      (cond
        ((= (strcase ltname) "DASHED")
         (entmake '((0 . "LTYPE") (100 . "AcDbSymbolTableRecord") (100 . "AcDbLinetypeTableRecord")
                    (2 . "DASHED") (70 . 0) (3 . "Dashed __ __ __") (72 . 65) (73 . 2) (40 . 18.0)
                    (49 . 12.0) (74 . 0) (49 . -6.0) (74 . 0)))
        )
        ((= (strcase ltname) "CENTER")
         (entmake '((0 . "LTYPE") (100 . "AcDbSymbolTableRecord") (100 . "AcDbLinetypeTableRecord")
                    (2 . "CENTER") (70 . 0) (3 . "Center ____ _ ____ _") (72 . 65) (73 . 4) (40 . 50.0)
                    (49 . 32.0) (74 . 0) (49 . -6.0) (74 . 0) (49 . 6.0) (74 . 0) (49 . -6.0) (74 . 0)))
        )
        ((= (strcase ltname) "DASHDOT")
         (entmake '((0 . "LTYPE") (100 . "AcDbSymbolTableRecord") (100 . "AcDbLinetypeTableRecord")
                    (2 . "DASHDOT") (70 . 0) (3 . "Dash dot __ . __ .") (72 . 65) (73 . 4) (40 . 24.0)
                    (49 . 12.0) (74 . 0) (49 . -6.0) (74 . 0) (49 . 0.0) (74 . 0) (49 . -6.0) (74 . 0)))
        )
        ((= (strcase ltname) "HIDDEN")
         (entmake '((0 . "LTYPE") (100 . "AcDbSymbolTableRecord") (100 . "AcDbLinetypeTableRecord")
                    (2 . "HIDDEN") (70 . 0) (3 . "Hidden _ _ _ _") (72 . 65) (73 . 2) (40 . 9.0)
                    (49 . 6.0) (74 . 0) (49 . -3.0) (74 . 0)))
        )
        ((= (strcase ltname) "PHANTOM")
         (entmake '((0 . "LTYPE") (100 . "AcDbSymbolTableRecord") (100 . "AcDbLinetypeTableRecord")
                    (2 . "PHANTOM") (70 . 0) (3 . "Phantom ____ _ _ ____") (72 . 65) (73 . 6) (40 . 62.0)
                    (49 . 32.0) (74 . 0) (49 . -6.0) (74 . 0) (49 . 6.0) (74 . 0) (49 . -6.0) (74 . 0)
                    (49 . 6.0) (74 . 0) (49 . -6.0) (74 . 0)))
        )
        (T nil)
      )
      (not (null (tblsearch "LTYPE" ltname)))
    )
  )
)

(defun hvac:ensure-layer (layname color ltype lweight / lt)
  (setq lt (if (and ltype (hvac:ensure-linetype ltype)) ltype "Continuous"))
  (if (not (tblsearch "LAYER" layname))
    (entmake
      (list
        '(0 . "LAYER")
        '(100 . "AcDbSymbolTableRecord")
        '(100 . "AcDbLayerTableRecord")
        (cons 2 layname)
        '(70 . 0)
        (cons 62 (if color color 7))
        (cons 6 lt)
        (cons 370 (if lweight lweight -3))
      )
    )
  )
  layname
)

(defun hvac:ensure-textstyle (stname / shx big)
  (if (not (tblsearch "STYLE" stname))
    (progn
      ;; 优先检测设计院最常用的国标 SHX + 大字体，否则回退至 txt.shx / 宋体
      (cond
        ((and (findfile "gbenor.shx") (findfile "gbcbig.shx"))
         (setq shx "gbenor.shx" big "gbcbig.shx")
        )
        ((and (findfile "simplex.shx") (findfile "hztxt.shx"))
         (setq shx "simplex.shx" big "hztxt.shx")
        )
        ((and (findfile "tssdeng.shx") (findfile "hztxt.shx"))
         (setq shx "tssdeng.shx" big "hztxt.shx")
        )
        (T
         (setq shx "simfang.ttf" big "")
        )
      )
      (entmake
        (list
          '(0 . "STYLE")
          '(100 . "AcDbSymbolTableRecord")
          '(100 . "AcDbTextStyleTableRecord")
          (cons 2 stname)
          '(70 . 0)
          '(40 . 0.0)
          '(41 . 0.75)
          '(50 . 0.0)
          '(71 . 0)
          '(42 . 300.0)
          (cons 3 shx)
          (cons 4 big)
        )
      )
    )
  )
  stname
)

;; ----------------------------------------------------------------------------
;; 5. XDATA 工程属性读写引擎 (AppID = "HVACPRO")
;;    存储格式: "TYPE=DUCT|SYS=SF|W=800|H=400|EL=3.20|Q=5000"
;; ----------------------------------------------------------------------------

(defun hvac:xdata-encode (alist / parts pair)
  (setq parts nil)
  (foreach pair alist
    (setq parts (cons (strcat (car pair) "=" (cdr pair)) parts))
  )
  (hvac:str-join (reverse parts) "|")
)

(defun hvac:xdata-decode (s / items res item eqpos)
  (setq res nil)
  (if (and s (= (type s) 'STR) (> (strlen s) 0))
    (foreach item (hvac:str-split s "|")
      (if (setq eqpos (hvac:str-pos "=" item))
        (setq res (cons (cons (substr item 1 (1- eqpos))
                              (substr item (1+ eqpos)))
                        res))
      )
    )
  )
  (reverse res)
)

(defun hvac:xdata-dxf (alist)
  (regapp *hvac-appid*)
  (list -3 (list *hvac-appid* (cons 1000 (hvac:xdata-encode alist))))
)

(defun hvac:xdata-get (ent / ed xd app-data raw)
  (if (and ent (setq ed (entget ent (list *hvac-appid*))))
    (if (setq xd (assoc -3 ed))
      (if (setq app-data (assoc *hvac-appid* (cdr xd)))
        (progn
          (setq raw (cdr (assoc 1000 (cdr app-data))))
          (hvac:xdata-decode raw)
        )
      )
    )
  )
)

(defun hvac:xdata-get-key (ent key default / al)
  (setq al (hvac:xdata-get ent))
  (if al (hvac:alist-get key al default) default)
)

(defun hvac:xdata-set (ent alist / ed new-xd)
  (if (and ent (setq ed (entget ent (list *hvac-appid*))))
    (progn
      (regapp *hvac-appid*)
      (setq new-xd (hvac:xdata-dxf alist))
      ;; 移除旧的 -3 字段后附加新的
      (setq ed (hvac:remove-group -3 ed))
      (entmod (append ed (list new-xd)))
    )
  )
)

;; 兼容无 vl-remove-if 的极旧或精简 LISP 环境
(defun hvac:remove-group (code ed / res item)
  (setq res nil)
  (foreach item ed
    (if (/= (car item) code)
      (setq res (cons item res))
    )
  )
  (reverse res)
)

(defun hvac:xdata-update (ent alist / ed cur pair new-xd)
  (if (and ent (setq ed (entget ent (list *hvac-appid*))))
    (progn
      (regapp *hvac-appid*)
      (setq cur (hvac:xdata-get ent))
      (foreach pair alist
        (setq cur (hvac:alist-set (car pair) (cdr pair) cur))
      )
      (setq new-xd (hvac:xdata-dxf cur))
      (setq ed (hvac:remove-group -3 ed))
      (entmod (append ed (list new-xd)))
    )
  )
)

;; ----------------------------------------------------------------------------
;; 6. 原生 DXF 图形实体创建引擎 (纯 entmakex，全版本零报错)
;; ----------------------------------------------------------------------------

(defun hvac:make-line (p1 p2 lay xdata / ed)
  (setq ed
    (list
      '(0 . "LINE")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbLine")
      (cons 10 (hvac:3d0 p1))
      (cons 11 (hvac:3d0 p2))
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-lwpoly (pts closed lay width xdata / ed p)
  (setq ed
    (list
      '(0 . "LWPOLYLINE")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbPolyline")
      (cons 90 (length pts))
      (cons 70 (if closed 1 0))
      (cons 43 (if width (float width) 0.0))
    )
  )
  (foreach p pts
    (setq ed (append ed (list (cons 10 (hvac:2d p)))))
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-lwpoly-bulge (pt-bulge-list closed lay width xdata / ed item)
  ;; pt-bulge-list: ((pt1 . bulge1) (pt2 . bulge2) ...)
  (setq ed
    (list
      '(0 . "LWPOLYLINE")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbPolyline")
      (cons 90 (length pt-bulge-list))
      (cons 70 (if closed 1 0))
      (cons 43 (if width (float width) 0.0))
    )
  )
  (foreach item pt-bulge-list
    (setq ed (append ed (list (cons 10 (hvac:2d (car item)))
                              (cons 42 (float (cdr item))))))
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-circle (cen rad lay xdata / ed)
  (setq ed
    (list
      '(0 . "CIRCLE")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbCircle")
      (cons 10 (hvac:3d0 cen))
      (cons 40 (float rad))
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-arc (cen rad a1 a2 lay xdata / ed)
  (setq ed
    (list
      '(0 . "ARC")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbCircle")
      (cons 10 (hvac:3d0 cen))
      (cons 40 (float rad))
      '(100 . "AcDbArc")
      (cons 50 (float a1))
      (cons 51 (float a2))
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-solid (p1 p2 p3 p4 lay xdata / ed)
  (setq ed
    (list
      '(0 . "SOLID")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbTrace")
      (cons 10 (hvac:3d0 p1))
      (cons 11 (hvac:3d0 p2))
      (cons 12 (hvac:3d0 p3))
      (cons 13 (hvac:3d0 (if p4 p4 p3)))
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-text (pt str h ang lay align xdata / st h72 v73 ed p3)
  ;; align: "L"=左下 "C"=居中 "MC"=正中 "ML"=左中 "MR"=右中 "R"=右下
  (setq st (hvac:ensure-textstyle (if *hvac-textstyle* *hvac-textstyle* "HVAC_TEXT")))
  (setq p3 (hvac:3d0 pt))
  (cond
    ((= align "MC") (setq h72 1 v73 2))
    ((= align "C")  (setq h72 1 v73 0))
    ((= align "ML") (setq h72 0 v73 2))
    ((= align "MR") (setq h72 2 v73 2))
    ((= align "R")  (setq h72 2 v73 0))
    (T              (setq h72 0 v73 0))
  )
  (setq ed
    (list
      '(0 . "TEXT")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbText")
      (cons 10 p3)
      (cons 40 (float h))
      (cons 1 str)
      (cons 50 (float ang))
      '(41 . 0.75)
      (cons 7 st)
      (cons 72 h72)
      (cons 11 p3)
      '(100 . "AcDbText")
      (cons 73 v73)
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-mtext (pt str h width lay attach xdata / st ed)
  ;; attach: 1=TL 2=TC 3=TR 4=ML 5=MC 6=MR 7=BL 8=BC 9=BR
  (setq st (hvac:ensure-textstyle (if *hvac-textstyle* *hvac-textstyle* "HVAC_TEXT")))
  (setq ed
    (list
      '(0 . "MTEXT")
      '(100 . "AcDbEntity")
      (cons 8 lay)
      '(100 . "AcDbMText")
      (cons 10 (hvac:3d0 pt))
      (cons 40 (float h))
      (cons 41 (float width))
      (cons 71 (if attach attach 1))
      '(72 . 1)
      (cons 1 str)
      (cons 7 st)
    )
  )
  (if xdata (setq ed (append ed (list (hvac:xdata-dxf xdata)))))
  (entmakex ed)
)

(defun hvac:make-rect (p1 p2 lay width xdata / x1 y1 x2 y2)
  (setq x1 (car p1) y1 (cadr p1) x2 (car p2) y2 (cadr p2))
  (hvac:make-lwpoly
    (list (list x1 y1) (list x2 y1) (list x2 y2) (list x1 y2))
    T lay width xdata
  )
)

(defun hvac:make-rect-cen (cen w h ang lay width xdata / hw hh pts p)
  (setq hw (* 0.5 (float w)) hh (* 0.5 (float h)))
  (setq pts
    (list
      (hvac:rot-pt (list (- hw) (- hh)) cen ang)
      (hvac:rot-pt (list hw (- hh)) cen ang)
      (hvac:rot-pt (list hw hh) cen ang)
      (hvac:rot-pt (list (- hw) hh) cen ang)
    )
  )
  (hvac:make-lwpoly pts T lay width xdata)
)

(defun hvac:rot-pt (local-pt cen ang / ca sa x y)
  (setq ca (cos ang) sa (sin ang) x (float (car local-pt)) y (float (cadr local-pt)))
  (list
    (+ (car cen) (- (* x ca) (* y sa)))
    (+ (cadr cen) (+ (* x sa) (* y ca)))
    0.0
  )
)

;; ----------------------------------------------------------------------------
;; 7. 多段线几何提取与面积/长度计算 (纯 AutoLISP，零 ActiveX 依赖)
;; ----------------------------------------------------------------------------

(defun hvac:lwpoly-verts (ent / ed res)
  (setq ed (entget ent) res nil)
  (foreach item ed
    (if (= (car item) 10)
      (setq res (cons (list (float (cadr item)) (float (caddr item))) res))
    )
  )
  (reverse res)
)

(defun hvac:lwpoly-closed-p (ent / ed f)
  (setq ed (entget ent))
  (setq f (cdr (assoc 70 ed)))
  (and f (= 1 (logand f 1)))
)

(defun hvac:poly-length (pts closed / i n tot p1 p2)
  (setq n (length pts) tot 0.0 i 0)
  (if (>= n 2)
    (progn
      (while (< i (1- n))
        (setq p1 (nth i pts) p2 (nth (1+ i) pts))
        (setq tot (+ tot (distance p1 p2)))
        (setq i (1+ i))
      )
      (if closed
        (setq tot (+ tot (distance (nth (1- n) pts) (nth 0 pts))))
      )
    )
  )
  tot
)

(defun hvac:poly-area (pts / i n sum p1 p2)
  ;; 鞋带公式 (Shoelace Formula) 计算任意多边形面积 (图纸单位平方)
  (setq n (length pts) sum 0.0 i 0)
  (if (>= n 3)
    (progn
      (while (< i n)
        (setq p1 (nth i pts))
        (setq p2 (nth (rem (1+ i) n) pts))
        (setq sum (+ sum (- (* (car p1) (cadr p2)) (* (car p2) (cadr p1)))))
        (setq i (1+ i))
      )
      (* 0.5 (abs sum))
    )
    0.0
  )
)

(defun hvac:str-ipos (sub str)
  ;; 忽略大小写子串检索 (用于图块库/城市库搜索)
  (if (and sub str)
    (hvac:str-pos (strcase sub) (strcase str))
    nil
  )
)

(defun hvac:str-display-width (s / i len b w)
  ;; 计算字符串在图面上的视觉字符宽度 (兼容 AutoCAD 2021+ Unicode 字符索引、UTF-8 字节索引与 GBK 双字节)
  (if (or (null s) (= (strlen s) 0))
    0.0
    (progn
      (setq len (strlen s) i 1 w 0.0)
      (while (<= i len)
        (setq b (ascii (substr s i 1)))
        (cond
          ((< b 128)
           (setq w (+ w 1.0) i (1+ i))
          )
          ((>= b 256)
           ;; AutoCAD 2021+ (LISPSYS>=1) 字符级 Unicode 索引，单个汉字长度为 1
           (setq w (+ w 1.85) i (1+ i))
          )
          ((= *hvac-encoding* "utf8")
           ;; 字节级 UTF-8 中文占 3 字节 (0xE0..0xEF)
           (setq w (+ w 1.85)
                 i (+ i (cond ((>= b 240) 4) ((>= b 224) 3) ((>= b 192) 2) (T 1))))
          )
          (T
           ;; GBK 双字节中文
           (setq w (+ w 1.85) i (+ i 2))
          )
        )
      )
      w
    )
  )
)

(defun hvac:parse-real-list (str / s parts res tok)
  ;; 解析逗号/空格分隔的数值列表
  (setq s (hvac:str-replace "，" "," (hvac:str-replace " " "," (hvac:str-trim str))))
  (setq parts (hvac:str-split s ",") res nil)
  (foreach tok parts
    (setq tok (hvac:str-trim tok))
    (if (hvac:str-is-num-p tok)
      (setq res (cons (atof tok) res))
    )
  )
  (reverse res)
)

(defun hvac:poly-centroid (pts / n i p1 p2 cross a2 cx cy sx sy p)
  ;; 精确鞋带面积加权重心 (Shoelace Centroid)，若退化则回退顶点平均
  (setq n (length pts))
  (cond
    ((= n 0) '(0.0 0.0 0.0))
    ((< n 3)
     (setq sx 0.0 sy 0.0)
     (foreach p pts (setq sx (+ sx (car p)) sy (+ sy (cadr p))))
     (list (/ sx (float n)) (/ sy (float n)) 0.0)
    )
    (T
     (setq i 0 a2 0.0 cx 0.0 cy 0.0)
     (while (< i n)
       (setq p1 (nth i pts) p2 (nth (rem (1+ i) n) pts))
       (setq cross (- (* (car p1) (cadr p2)) (* (car p2) (cadr p1))))
       (setq a2 (+ a2 cross)
             cx (+ cx (* (+ (car p1) (car p2)) cross))
             cy (+ cy (* (+ (cadr p1) (cadr p2)) cross)))
       (setq i (1+ i))
     )
     (if (> (abs a2) 1e-6)
       (list (/ cx (* 3.0 a2)) (/ cy (* 3.0 a2)) 0.0)
       (progn
         (setq sx 0.0 sy 0.0)
         (foreach p pts (setq sx (+ sx (car p)) sy (+ sy (cadr p))))
         (list (/ sx (float n)) (/ sy (float n)) 0.0)
       )
     )
    )
  )
)

(defun hvac:ent-length (ent / ed etype pts closed r a1 a2 da)
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "LINE")
     (distance (hvac:2d (cdr (assoc 10 ed))) (hvac:2d (cdr (assoc 11 ed))))
    )
    ((= etype "LWPOLYLINE")
     (setq pts (hvac:lwpoly-verts ent))
     (setq closed (hvac:lwpoly-closed-p ent))
     (hvac:poly-length pts closed)
    )
    ((= etype "CIRCLE")
     (* 2.0 *hvac-pi* (cdr (assoc 40 ed)))
    )
    ((= etype "ARC")
     (setq r (cdr (assoc 40 ed))
           a1 (cdr (assoc 50 ed))
           a2 (cdr (assoc 51 ed))
           da (- a2 a1))
     (if (< da 0.0) (setq da (+ da (* 2.0 *hvac-pi*))))
     (* r da)
    )
    (T 0.0)
  )
)

(defun hvac:ent-closed-p (ent / ed etype pts)
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "CIRCLE") T)
    ((= etype "LWPOLYLINE")
     (setq pts (hvac:lwpoly-verts ent))
     (and (>= (length pts) 3)
          (or (hvac:lwpoly-closed-p ent)
              (< (distance (car pts) (last pts)) 1.0)))
    )
    (T nil)
  )
)

(defun hvac:ent-area (ent / ed etype pts r)
  ;; 仅对真正闭合的多段线或圆计算面积，防止开放管线报假面积
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "LWPOLYLINE")
     (if (hvac:ent-closed-p ent)
       (progn
         (setq pts (hvac:lwpoly-verts ent))
         (hvac:poly-area pts)
       )
       0.0
     )
    )
    ((= etype "CIRCLE")
     (setq r (cdr (assoc 40 ed)))
     (* *hvac-pi* r r)
    )
    (T 0.0)
  )
)

(defun hvac:pt-seg-dist (pt p1 p2 / dx dy len2 tval px py)
  (setq dx (- (car p2) (car p1)) dy (- (cadr p2) (cadr p1)))
  (setq len2 (+ (* dx dx) (* dy dy)))
  (if (< len2 1e-9)
    (distance (hvac:2d pt) (hvac:2d p1))
    (progn
      (setq tval (/ (+ (* (- (car pt) (car p1)) dx) (* (- (cadr pt) (cadr p1)) dy)) len2))
      (setq tval (hvac:clamp tval 0.0 1.0))
      (setq px (+ (car p1) (* tval dx)) py (+ (cadr p1) (* tval dy)))
      (distance (hvac:2d pt) (list px py))
    )
  )
)

(defun hvac:pt-seg-proj (pt p1 p2 / dx dy len2 tval)
  ;; 返回点 pt 在线段 p1-p2 上的垂足坐标 (3D z=0)
  (setq dx (- (car p2) (car p1)) dy (- (cadr p2) (cadr p1)))
  (setq len2 (+ (* dx dx) (* dy dy)))
  (if (< len2 1e-9)
    (hvac:3d0 p1)
    (progn
      (setq tval (hvac:clamp (/ (+ (* (- (car pt) (car p1)) dx) (* (- (cadr pt) (cadr p1)) dy)) len2) 0.0 1.0))
      (list (+ (car p1) (* tval dx)) (+ (cadr p1) (* tval dy)) 0.0)
    )
  )
)

(defun hvac:ent-segments (ent / ed etype pts closed n i res)
  ;; 提取 LINE 或 LWPOLYLINE 的全部折线段: ((p1 p2 idx) ...)
  (setq ed (entget ent) etype (cdr (assoc 0 ed)) res nil)
  (cond
    ((= etype "LINE")
     (setq res (list (list (hvac:3d0 (cdr (assoc 10 ed))) (hvac:3d0 (cdr (assoc 11 ed))) 0)))
    )
    ((= etype "LWPOLYLINE")
     (setq pts (mapcar 'hvac:3d0 (hvac:lwpoly-verts ent))
           closed (hvac:lwpoly-closed-p ent)
           n (length pts)
           i 0)
     (while (< i (1- n))
       (setq res (cons (list (nth i pts) (nth (1+ i) pts) i) res))
       (setq i (1+ i))
     )
     (if (and closed (>= n 3))
       (setq res (cons (list (nth (1- n) pts) (nth 0 pts) (1- n)) res))
     )
     (setq res (reverse res))
    )
  )
  res
)

(defun hvac:closest-seg-on-ent (ent pt / segs best-d best-res seg p1 p2 idx fp d)
  ;; 在任意 LINE 或多段 LWPOLYLINE 上查找离 pt 最近的具体折线段
  ;; 返回: (垂足点 线段方向角 起点p1 终点p2 段索引 最小距离)
  (setq segs (hvac:ent-segments ent) best-d nil best-res nil)
  (foreach seg segs
    (setq p1 (nth 0 seg) p2 (nth 1 seg) idx (nth 2 seg))
    (setq fp (hvac:pt-seg-proj pt p1 p2))
    (setq d (distance (hvac:2d pt) (hvac:2d fp)))
    (if (or (null best-d) (< d best-d))
      (setq best-d d
            best-res (list fp (angle p1 p2) p1 p2 idx d))
    )
  )
  best-res
)

(defun hvac:split-lwpoly-gap (ent seg-idx ip gap / ed pts closed lay pw xd n i p-a p-b ang pt1 pt2 pts1 pts2)
  ;; 在 LWPOLYLINE 的第 seg-idx 段上于交点 ip 处按半径 gap 精准留隙打断，保留图层/线宽/XDATA
  (setq ed (entget ent)
        pts (mapcar 'hvac:3d0 (hvac:lwpoly-verts ent))
        closed (hvac:lwpoly-closed-p ent)
        lay (cdr (assoc 8 ed))
        pw (if (assoc 43 ed) (cdr (assoc 43 ed)) 0.0)
        xd (hvac:xdata-get ent)
        n (length pts))
  (if (and (not closed) (>= n 2) (>= seg-idx 0) (< seg-idx (1- n)))
    (progn
      (setq p-a (nth seg-idx pts) p-b (nth (1+ seg-idx) pts))
      (setq ang (angle p-a p-b))
      (setq pt1 (polar (hvac:3d0 ip) (+ ang *hvac-pi*) gap)
            pt2 (polar (hvac:3d0 ip) ang gap))
      (if (and (> (distance (hvac:2d p-a) (hvac:2d ip)) gap)
               (> (distance (hvac:2d ip) (hvac:2d p-b)) gap))
        (progn
          ;; 前半段: 0..seg-idx + pt1
          (setq pts1 nil i 0)
          (while (<= i seg-idx)
            (setq pts1 (append pts1 (list (nth i pts))) i (1+ i))
          )
          (setq pts1 (append pts1 (list pt1)))
          ;; 后半段: pt2 + (seg-idx+1)..(n-1)
          (setq pts2 (list pt2) i (1+ seg-idx))
          (while (< i n)
            (setq pts2 (append pts2 (list (nth i pts))) i (1+ i))
          )
          (entdel ent)
          (hvac:make-lwpoly pts1 nil lay pw xd)
          (hvac:make-lwpoly pts2 nil lay pw xd)
          T
        )
        nil
      )
    )
    nil
  )
)

;; ----------------------------------------------------------------------------
;; 8. 通用国标 CAD 表格绘制引擎 (纯 LINE + TEXT，全版本零兼容问题)
;; ----------------------------------------------------------------------------

(defun hvac:draw-table (ins-pt title headers col-widths rows lay / sc rh th tw total-h x0 y0 y-cur x-cur i col row w cell)
  (hvac:ensure-layer lay 7 "Continuous" 25)
  (setq sc (if *hvac-scale* (float *hvac-scale*) 100.0))
  (setq th (* 2.8 sc))
  (setq rh (* 7.5 sc))
  (setq tw 0.0)
  (foreach w col-widths (setq tw (+ tw (* w sc))))
  (setq x0 (car ins-pt) y0 (cadr ins-pt))

  ;; 标题行
  (if (and title (> (strlen title) 0))
    (progn
      (hvac:make-text (list (+ x0 (* 0.5 tw)) (+ y0 (* 3.0 sc))) title (* 4.2 sc) 0.0 lay "C" nil)
    )
  )

  ;; 外框与横线
  (setq total-h (* rh (+ 1 (length rows))))
  (hvac:make-rect (list x0 y0) (list (+ x0 tw) (- y0 total-h)) lay (* 0.4 sc) nil)
  ;; 表头下双线加粗分隔
  (hvac:make-line (list x0 (- y0 rh)) (list (+ x0 tw) (- y0 rh)) lay nil)
  (hvac:make-line (list x0 (- y0 rh (* 0.35 sc))) (list (+ x0 tw) (- y0 rh (* 0.35 sc))) lay nil)

  ;; 各数据行横线
  (setq i 2)
  (while (<= i (length rows))
    (setq y-cur (- y0 (* i rh)))
    (hvac:make-line (list x0 y-cur) (list (+ x0 tw) y-cur) lay nil)
    (setq i (1+ i))
  )

  ;; 竖线
  (setq x-cur x0 i 0)
  (while (< i (1- (length col-widths)))
    (setq x-cur (+ x-cur (* (nth i col-widths) sc)))
    (hvac:make-line (list x-cur y0) (list x-cur (- y0 total-h)) lay nil)
    (setq i (1+ i))
  )

  ;; 写入表头文字
  (setq x-cur x0 i 0)
  (foreach col headers
    (setq w (* (nth i col-widths) sc))
    (hvac:make-text (list (+ x-cur (* 0.5 w)) (- y0 (* 0.5 rh))) col th 0.0 lay "MC" nil)
    (setq x-cur (+ x-cur w) i (1+ i))
  )

  ;; 写入数据行文字
  (setq y-cur (- y0 rh))
  (foreach row rows
    (setq x-cur x0 i 0)
    (foreach cell row
      (setq w (* (nth i col-widths) sc))
      (hvac:make-text
        (list (+ x-cur (* 0.5 w)) (- y-cur (* 0.5 rh)))
        (hvac:to-str cell)
        (* 2.5 sc) 0.0 lay "MC" nil
      )
      (setq x-cur (+ x-cur w) i (1+ i))
    )
    (setq y-cur (- y-cur rh))
  )
  total-h
)

(defun hvac:list-index (item lst / i found)
  (setq i 0 found nil)
  (while (and (not found) (< i (length lst)))
    (if (= (nth i lst) item)
      (setq found i)
      (setq i (1+ i))
    )
  )
  found
)

;; ----------------------------------------------------------------------------
;; 9. 通用 CSV 报表导出器 (Excel 直接打开中文不乱码)
;; ----------------------------------------------------------------------------

(defun hvac:csv-escape (s / str)
  (setq str (if (= (type s) 'STR) s (if (numberp s) (hvac:num-str s 2) "")))
  (if (or (hvac:str-pos "," str) (hvac:str-pos "\"" str))
    (strcat "\"" (hvac:str-replace "\"" "\"\"" str) "\"")
    str
  )
)

(defun hvac:write-csv (filepath headers rows / f row cells)
  (if (and filepath (setq f (open filepath "w")))
    (progn
      ;; UTF-8 模式下写入 UTF-8 BOM (EF BB BF)，确保中文版 Excel 双击打开不乱码
      (if (= *hvac-encoding* "utf8")
        (princ (strcat (chr 239) (chr 187) (chr 191)) f)
      )
      (write-line (hvac:str-join (mapcar 'hvac:csv-escape headers) ",") f)
      (foreach row rows
        (write-line (hvac:str-join (mapcar 'hvac:csv-escape row) ",") f)
      )
      (close f)
      T
    )
    nil
  )
)

;; ----------------------------------------------------------------------------
;; 10. DCL 对话框辅助加载器
;; ----------------------------------------------------------------------------

(defun hvac:open-dialog (dlg-name / dcl-path dcl-id)
  (setq dcl-path (hvac:resolve-dcl-path))
  (if (null dcl-path)
    (progn
      (princ "\n[GeekLab 暖通社] 未找到对话框文件 hvacpro.dcl，请检查安装目录。")
      nil
    )
    (progn
      (setq dcl-id (load_dialog dcl-path))
      (if (or (null dcl-id) (< dcl-id 0))
        (progn
          (princ (strcat "\n[GeekLab 暖通社] 无法加载对话框文件: " dcl-path))
          nil
        )
        (if (not (new_dialog dlg-name dcl-id))
          (progn
            (unload_dialog dcl-id)
            (princ (strcat "\n[GeekLab 暖通社] 无法打开对话框定义: " dlg-name))
            nil
          )
          dcl-id
        )
      )
    )
  )
)

(defun hvac:populate-list (key items)
  (start_list key)
  (mapcar 'add_list items)
  (end_list)
)

;; 纯 AutoLISP 安全转字符串 (零 vl-* 依赖)
(defun hvac:to-str (v)
  (cond
    ((= (type v) 'STR) v)
    ((= (type v) 'INT) (itoa v))
    ((= (type v) 'REAL) (rtos v 2 3))
    ((null v) "")
    (T "")
  )
)

;; ----------------------------------------------------------------------------
;; 11. GeekLab v4.0 通用增强几何、多边形判定、CSV解析、文字与排序工具
;; ----------------------------------------------------------------------------

(defun hvac:zero-pad (n digits / s)
  ;; 将整数补前导零，例如 (hvac:zero-pad 5 2) -> "05"
  (setq s (itoa (fix n)))
  (while (< (strlen s) digits)
    (setq s (strcat "0" s))
  )
  s
)

(defun hvac:today-str (/ cd s)
  ;; 从 AutoCAD CDATE 读取当前日期并格式化为 YYYY.MM.DD
  (setq cd (getvar "CDATE"))
  (if (numberp cd)
    (progn
      (setq s (rtos cd 2 0))
      (if (>= (strlen s) 8)
        (strcat (substr s 1 4) "." (substr s 5 2) "." (substr s 7 2))
        "2026.12.24"
      )
    )
    "2026.12.24"
  )
)

(defun hvac:sort-by-num (pairs asc / res item inserted out k cur)
  ;; 纯 AutoLISP 数值键插入排序: pairs = ((num . payload) ...), asc = T 升序 / nil 降序
  (setq res nil)
  (foreach item pairs
    (setq k (car item) inserted nil out nil)
    (foreach cur res
      (if (and (not inserted) (if asc (< k (car cur)) (> k (car cur))))
        (progn
          (setq out (append out (list item cur)))
          (setq inserted T)
        )
        (setq out (append out (list cur)))
      )
    )
    (if (not inserted) (setq out (append out (list item))))
    (setq res out)
  )
  res
)

(defun hvac:mtext-plain (raw / s i len c ch next res skip-semi)
  ;; 剥离 MTEXT 常见格式控制码 (如 \P, {\fSimSun;...}, \A1;, \H...;) 返回纯可读文本
  (if (or (null raw) (/= (type raw) 'STR))
    ""
    (progn
      (setq s (hvac:str-replace "\\P" " " raw)
            s (hvac:str-replace "\\p" " " s)
            s (hvac:str-replace "\\~" " " s)
            len (strlen s) i 1 res "")
      (while (<= i len)
        (setq c (substr s i 1))
        (cond
          ((or (= c "{") (= c "}"))
           (setq i (1+ i))
          )
          ((and (= c "\\") (< i len))
           (setq next (substr s (1+ i) 1))
           (cond
             ((member next '("\\" "{" "}"))
              (setq res (strcat res next) i (+ i 2))
             )
             ((member next '("f" "F" "H" "W" "Q" "T" "C" "A" "S" "p" "L" "l" "O" "o"))
              ;; 跳过直到分号 ;
              (setq i (+ i 2) skip-semi T)
              (while (and skip-semi (<= i len))
                (if (= (substr s i 1) ";")
                  (setq skip-semi nil)
                )
                (setq i (1+ i))
              )
             )
             (T
              (setq i (+ i 2))
             )
           )
          )
          (T
           (setq res (strcat res c) i (1+ i))
          )
        )
      )
      (hvac:str-trim res)
    )
  )
)

(defun hvac:ent-text-str (ent / ed etype s)
  ;; 安全读取 TEXT / MTEXT / ATTRIB 纯文字内容 (支持长 MTEXT 组码 3 拼接)
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((or (= etype "TEXT") (= etype "ATTRIB"))
     (hvac:str-trim (if (cdr (assoc 1 ed)) (cdr (assoc 1 ed)) ""))
    )
    ((= etype "MTEXT")
     (setq s "")
     (foreach item ed
       (if (or (= (car item) 3) (= (car item) 1))
         (setq s (strcat s (cdr item)))
       )
     )
     (hvac:mtext-plain s)
    )
    (T "")
  )
)

(defun hvac:ent-bbox (ent / ed etype p1 p2 pts minx miny maxx maxy p cen r th tw ang)
  ;; 纯 DXF 2D 包围盒计算 (零 ActiveX 依赖): 返回 ((minx miny) (maxx maxy)) 或 nil
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((= etype "LINE")
     (setq p1 (cdr (assoc 10 ed)) p2 (cdr (assoc 11 ed)))
     (list (list (min (car p1) (car p2)) (min (cadr p1) (cadr p2)))
           (list (max (car p1) (car p2)) (max (cadr p1) (cadr p2))))
    )
    ((= etype "LWPOLYLINE")
     (setq pts (hvac:lwpoly-verts ent))
     (if pts
       (progn
         (setq minx (car (car pts)) maxx minx miny (cadr (car pts)) maxy miny)
         (foreach p pts
           (if (< (car p) minx) (setq minx (car p)))
           (if (> (car p) maxx) (setq maxx (car p)))
           (if (< (cadr p) miny) (setq miny (cadr p)))
           (if (> (cadr p) maxy) (setq maxy (cadr p)))
         )
         (list (list minx miny) (list maxx maxy))
       )
       nil
     )
    )
    ((or (= etype "CIRCLE") (= etype "ARC"))
     (setq cen (cdr (assoc 10 ed)) r (cdr (assoc 40 ed)))
     (list (list (- (car cen) r) (- (cadr cen) r))
           (list (+ (car cen) r) (+ (cadr cen) r)))
    )
    ((or (= etype "TEXT") (= etype "ATTRIB") (= etype "MTEXT"))
     (setq p1 (if (and (= etype "TEXT") (assoc 11 ed) (> (cdr (assoc 72 ed)) 0))
                (cdr (assoc 11 ed))
                (cdr (assoc 10 ed)))
           th (if (cdr (assoc 40 ed)) (cdr (assoc 40 ed)) 250.0)
           tw (* (max 1.0 (hvac:str-display-width (hvac:ent-text-str ent))) th 0.65))
     (if (= etype "MTEXT")
       (list (list (car p1) (- (cadr p1) th))
             (list (+ (car p1) tw) (cadr p1)))
       (list (list (car p1) (cadr p1))
             (list (+ (car p1) tw) (+ (cadr p1) th)))
     )
    )
    ((= etype "INSERT")
     (setq cen (cdr (assoc 10 ed))
           r (* 250.0 (max 1.0 (abs (if (cdr (assoc 41 ed)) (cdr (assoc 41 ed)) 1.0)))))
     (list (list (- (car cen) r) (- (cadr cen) r))
           (list (+ (car cen) r) (+ (cadr cen) r)))
    )
    ((= etype "SOLID")
     (setq pts (list (cdr (assoc 10 ed)) (cdr (assoc 11 ed)) (cdr (assoc 12 ed)) (cdr (assoc 13 ed))))
     (setq minx (car (car pts)) maxx minx miny (cadr (car pts)) maxy miny)
     (foreach p pts
       (if p
         (progn
           (if (< (car p) minx) (setq minx (car p)))
           (if (> (car p) maxx) (setq maxx (car p)))
           (if (< (cadr p) miny) (setq miny (cadr p)))
           (if (> (cadr p) maxy) (setq maxy (cadr p)))
         )
       )
     )
     (list (list minx miny) (list maxx maxy))
    )
    ((assoc 10 ed)
     (setq cen (cdr (assoc 10 ed)))
     (list (list (car cen) (cadr cen)) (list (car cen) (cadr cen)))
    )
    (T nil)
  )
)

(defun hvac:ent-center (ent / bb)
  (setq bb (hvac:ent-bbox ent))
  (if bb
    (list (* 0.5 (+ (caar bb) (caadr bb)))
          (* 0.5 (+ (cadar bb) (cadadr bb)))
          0.0)
    nil
  )
)

(defun hvac:bbox-overlap-p (b1 b2 pad)
  ;; 检测两个 2D 包围盒是否重叠 (pad > 0 留间隙, pad < 0 收缩容差)
  (and b1 b2
       (<= (- (caar b1) pad) (+ (caadr b2) pad))
       (>= (+ (caadr b1) pad) (- (caar b2) pad))
       (<= (- (cadar b1) pad) (+ (cadadr b2) pad))
       (>= (+ (cadadr b1) pad) (- (cadar b2) pad)))
)

(defun hvac:pt-in-poly-p (pt pts / px py n i j p1 p2 x1 y1 x2 y2 inside xint)
  ;; 精确射线法点在多边形内判定 (支持任意凸/凹房间边界)
  (setq n (length pts) px (car pt) py (cadr pt) inside nil)
  (if (>= n 3)
    (progn
      (setq i 0 j (1- n))
      (while (< i n)
        (setq p1 (nth i pts) p2 (nth j pts))
        (setq x1 (car p1) y1 (cadr p1) x2 (car p2) y2 (cadr p2))
        (if (and (/= (> y1 py) (> y2 py))
                 (> (abs (- y2 y1)) 1e-9))
          (progn
            (setq xint (+ x1 (/ (* (- py y1) (- x2 x1)) (- y2 y1))))
            (if (< px xint) (setq inside (not inside)))
          )
        )
        (setq j i i (1+ i))
      )
    )
  )
  inside
)

(defun hvac:move-ent-delta (ent dx dy / ed etype new-ed item p)
  ;; 纯底层位移图元 (dx dy)，不触发捕捉漂移，保护 MTEXT 组码 11 旋转矢量
  (setq ed (entget ent) etype (cdr (assoc 0 ed)))
  (cond
    ((member etype '("CIRCLE" "ARC" "INSERT" "MTEXT" "POINT"))
     (setq new-ed nil)
     (foreach item ed
       (if (= (car item) 10)
         (setq p (cdr item)
               new-ed (cons (cons 10 (list (+ (car p) dx) (+ (cadr p) dy) (if (caddr p) (caddr p) 0.0))) new-ed))
         (setq new-ed (cons item new-ed))
       )
     )
     (entmod (reverse new-ed))
    )
    ((member etype '("LINE" "SOLID"))
     (setq new-ed nil)
     (foreach item ed
       (if (member (car item) '(10 11 12 13))
         (setq p (cdr item)
               new-ed (cons (cons (car item) (list (+ (car p) dx) (+ (cadr p) dy) (if (caddr p) (caddr p) 0.0))) new-ed))
         (setq new-ed (cons item new-ed))
       )
     )
     (entmod (reverse new-ed))
    )
    ((or (= etype "TEXT") (= etype "ATTRIB"))
     (setq new-ed nil)
     (foreach item ed
       (if (member (car item) '(10 11))
         (setq p (cdr item)
               new-ed (cons (cons (car item) (list (+ (car p) dx) (+ (cadr p) dy) (if (caddr p) (caddr p) 0.0))) new-ed))
         (setq new-ed (cons item new-ed))
       )
     )
     (entmod (reverse new-ed))
    )
    ((= etype "LWPOLYLINE")
     (setq new-ed nil)
     (foreach item ed
       (if (= (car item) 10)
         (setq p (cdr item)
               new-ed (cons (cons 10 (list (+ (car p) dx) (+ (cadr p) dy))) new-ed))
         (setq new-ed (cons item new-ed))
       )
     )
     (entmod (reverse new-ed))
    )
    (T
     (hvac:osnap-off)
     (command "_.MOVE" ent "" '(0.0 0.0 0.0) (list dx dy 0.0))
     (hvac:osnap-restore)
    )
  )
)

(defun hvac:parse-csv-line (line / s len i c in-q cur fields)
  ;; 标准 RFC-4180 CSV 行解析器 (支持引号内逗号、双引号转义及自动剥离 UTF-8 BOM)
  (if (or (null line) (= (strlen line) 0))
    nil
    (progn
      (setq s line)
      ;; 剥离 UTF-8 BOM (EF BB BF 或 Unicode U+FEFF)
      (if (and (>= (strlen s) 3)
               (= (ascii (substr s 1 1)) 239)
               (= (ascii (substr s 2 1)) 187)
               (= (ascii (substr s 3 1)) 191))
        (setq s (substr s 4))
      )
      (if (and (>= (strlen s) 1) (= (ascii (substr s 1 1)) 65279))
        (setq s (substr s 2))
      )
      (setq len (strlen s) i 1 in-q nil cur "" fields nil)
      (while (<= i len)
        (setq c (substr s i 1))
        (cond
          ((= c "\"")
           (if (and in-q (< i len) (= (substr s (1+ i) 1) "\""))
             (setq cur (strcat cur "\"") i (+ i 2))
             (setq in-q (not in-q) i (1+ i))
           )
          )
          ((and (not in-q) (= c ","))
           (setq fields (cons (hvac:str-trim cur) fields) cur "" i (1+ i))
          )
          (T
           (setq cur (strcat cur c) i (1+ i))
          )
        )
      )
      (reverse (cons (hvac:str-trim cur) fields))
    )
  )
)

(defun hvac:read-csv (filepath / f line rows parsed)
  (setq rows nil)
  (if (and filepath (findfile filepath) (setq f (open filepath "r")))
    (progn
      (while (setq line (read-line f))
        (if (> (strlen (hvac:str-trim line)) 0)
          (if (setq parsed (hvac:parse-csv-line line))
            (setq rows (cons parsed rows))
          )
        )
      )
      (close f)
    )
  )
  (reverse rows)
)


(princ)
