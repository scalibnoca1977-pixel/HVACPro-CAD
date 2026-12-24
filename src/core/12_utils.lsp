;;; ============================================================================
;;; HVACPro - 12_utils.lsp
;;; 设计院日常高频效率工具模块 (11个核心命令，对标源泉建筑/贱人工具箱)
;;; 命令: DTCL(底图变灰锁定), Z0(Z轴归零), ZTTH(字体乱码修复), QLTU(深度清图),
;;;       TCGB/TCGD/TCKQ/TCJD/TCCZ(图层快捷控制), WZJS(文字数字批量运算), TKCR(国标图框/目录)
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 58: DTCL - 建筑底图深度变淡灰色并锁定 (含非ByLayer实体与图块内部深度变灰!)
;; ----------------------------------------------------------------------------

(defun hvac:set-ent-gray (ent col / ed lname)
  (setq ed (entget ent) lname (cdr (assoc 8 ed)))
  (if (and lname (not (wcmatch (strcase lname) "H-*")))
    (progn
      ;; 清除实体的硬编码覆盖色 (62) 与真彩色 (420)，改为随层 (ByLayer)
      (if (assoc 420 ed) (setq ed (hvac:remove-group 420 ed)))
      (if (assoc 62 ed)
        (setq ed (subst (cons 62 col) (assoc 62 ed) ed))
        (setq ed (append ed (list (cons 62 col))))
      )
      (entmod ed)
      T
    )
    nil
  )
)

(defun c:DTCL (/ col lock-ans deep-ans lay-rec lname lay-ent ed flg cnt
                 ss i ent-cnt blk-rec bname bent sub-ent blk-cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq col (cond ((getint "\n底图统一颜色号 (推荐 8=深灰 / 9=浅灰 / 252=极淡灰) <8>: ")) (8)))
  (initget "Yes No")
  (setq lock-ans (getkword "\n是否同时锁定非暖通(H-*)底图图层? [Yes/No] <Yes>: "))
  (if (null lock-ans) (setq lock-ans "Yes"))
  (initget "Yes No")
  (setq deep-ans (getkword "\n是否深度清除实体覆盖色及建筑图块内部颜色? [Yes/No] <Yes>: "))
  (if (null deep-ans) (setq deep-ans "Yes"))

  ;; 1. 所有非暖通图层统一改灰、线宽归零
  (setq lay-rec (tblnext "LAYER" T) cnt 0)
  (while lay-rec
    (setq lname (cdr (assoc 2 lay-rec)))
    (if (and (not (wcmatch (strcase lname) "H-*"))
             (/= (strcase lname) "DEFPOINTS"))
      (progn
        (setq lay-ent (tblobjname "LAYER" lname))
        (if lay-ent
          (progn
            (setq ed (entget lay-ent))
            (setq ed (subst (cons 62 (if (< (cdr (assoc 62 ed)) 0) (- (abs col)) (abs col)))
                            (assoc 62 ed) ed))
            (if (assoc 370 ed)
              (setq ed (subst '(370 . 0) (assoc 370 ed) ed))
            )
            (entmod ed)
            (setq cnt (1+ cnt))
          )
        )
      )
    )
    (setq lay-rec (tblnext "LAYER"))
  )

  ;; 2. 深度清理非暖通模型实体和图块定义内部的硬编码颜色 (需在锁定图层前执行)
  (setq ent-cnt 0 blk-cnt 0)
  (if (= deep-ans "Yes")
    (progn
      (setq ss (ssget "X"))
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss))
            (if (hvac:set-ent-gray (ssname ss i) 256)
              (setq ent-cnt (1+ ent-cnt))
            )
            (setq i (1+ i))
          )
        )
      )
      (setq blk-rec (tblnext "BLOCK" T))
      (while blk-rec
        (setq bname (cdr (assoc 2 blk-rec)))
        (if (and bname (> (strlen bname) 0) (/= (substr bname 1 1) "*")
                 (not (wcmatch (strcase bname) "H-*"))
                 (not (wcmatch (strcase bname) "HVAC*")))
          (progn
            (setq bent (cdr (assoc -2 blk-rec)))
            (while bent
              (hvac:set-ent-gray bent (abs col))
              (setq bent (entnext bent))
            )
            (setq blk-cnt (1+ blk-cnt))
          )
        )
        (setq blk-rec (tblnext "BLOCK"))
      )
    )
  )

  ;; 3. 最后锁定非暖通底图图层
  (if (= lock-ans "Yes")
    (progn
      (setq lay-rec (tblnext "LAYER" T))
      (while lay-rec
        (setq lname (cdr (assoc 2 lay-rec)))
        (if (and (not (wcmatch (strcase lname) "H-*"))
                 (/= (strcase lname) "DEFPOINTS")
                 (setq lay-ent (tblobjname "LAYER" lname)))
          (progn
            (setq ed (entget lay-ent) flg (cdr (assoc 70 ed)))
            (entmod (subst (cons 70 (logior flg 4)) (assoc 70 ed) ed))
          )
        )
        (setq lay-rec (tblnext "LAYER"))
      )
    )
  )
  (if (and command-s (= (type command-s) 'SUBR))
    (command-s "_.REGEN")
    (command "_.REGEN")
  )
  (princ (strcat "\n[DTCL] 建筑底图深度变灰完成: " (itoa cnt) " 个图层"
                 (if (= deep-ans "Yes") (strcat " / " (itoa ent-cnt) " 个实体 / " (itoa blk-cnt) " 个图块内部") "")
                 " 设为 " (itoa col) " 号灰" (if (= lock-ans "Yes") "并锁定。" "。")))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 59: Z0 - 全图或框选对象 Z 轴一键归零 (彻底根治 3D 捕捉算量错误与打不断!)
;; ----------------------------------------------------------------------------

(defun hvac:zero-pt-dxf (code ed / pair pt)
  (if (setq pair (assoc code ed))
    (progn
      (setq pt (cdr pair))
      (if (and (listp pt) (>= (length pt) 3) (/= (caddr pt) 0.0))
        (subst (list code (car pt) (cadr pt) 0.0) pair ed)
        ed
      )
    )
    ed
  )
)

(defun c:Z0 (/ ss i ent ed etype cnt changed)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选要 Z 轴归零的图元 (直接回车处理当前空间全部图元): ")
  (setq ss (ssget))
  (if (null ss) (setq ss (ssget "X")))
  (if ss
    (progn
      (setq i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) etype (cdr (assoc 0 ed)) changed nil)
        (cond
          ((= etype "LWPOLYLINE")
           (if (and (assoc 38 ed) (/= (cdr (assoc 38 ed)) 0.0))
             (progn
               (setq ed (subst '(38 . 0.0) (assoc 38 ed) ed))
               (setq changed T)
             )
           )
          )
          ((member etype '("LINE" "CIRCLE" "ARC" "TEXT" "MTEXT" "INSERT" "POINT" "SOLID"))
           (setq ed (hvac:zero-pt-dxf 10 ed))
           (setq ed (hvac:zero-pt-dxf 11 ed))
           (setq ed (hvac:zero-pt-dxf 12 ed))
           (setq ed (hvac:zero-pt-dxf 13 ed))
           (setq changed T)
          )
        )
        (if changed
          (progn
            (entmod ed)
            (setq cnt (1+ cnt))
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[Z0] 已完成 " (itoa cnt) " 个图元的 Z 轴归零处理 (标高=0.0)。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 60: ZTTH - 全图字体批量替换与问号乱码一键修复
;; ----------------------------------------------------------------------------

(defun c:ZTTH (/ mode shx big st-rec sname st-ent ed cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "GB HZ FangSong")
  (setq mode (getkword "\n选择目标字体方案 [国标SHX(GB: gbenor+gbcbig)/经典SHX(HZ: simplex+hztxt)/仿宋TTF(FangSong)] <GB>: "))
  (if (null mode) (setq mode "GB"))
  (cond
    ((= mode "HZ")       (setq shx "simplex.shx" big "hztxt.shx"))
    ((= mode "FangSong") (setq shx "simfang.ttf" big ""))
    (T                   (setq shx "gbenor.shx"  big "gbcbig.shx"))
  )
  (setq st-rec (tblnext "STYLE" T) cnt 0)
  (while st-rec
    (setq sname (cdr (assoc 2 st-rec)))
    (if (and sname (> (strlen sname) 0) (/= (substr sname 1 1) "*"))
      (progn
        (setq st-ent (tblobjname "STYLE" sname))
        (if st-ent
          (progn
            (setq ed (entget st-ent))
            (setq ed (subst (cons 3 shx) (assoc 3 ed) ed))
            (setq ed (subst (cons 4 big) (assoc 4 ed) ed))
            (entmod ed)
            (setq cnt (1+ cnt))
          )
        )
      )
    )
    (setq st-rec (tblnext "STYLE"))
  )
  (if (and command-s (= (type command-s) 'SUBR))
    (command-s "_.REGEN")
    (command "_.REGEN")
  )
  (princ (strcat "\n[ZTTH] 已统一修复 " (itoa cnt) " 个文字样式为 " shx
                 (if (> (strlen big) 0) (strcat " + " big) "") "。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 61: QLTU - 深度清图与垃圾图元清理 (空文字/零长线 + 全部 Purge)
;; ----------------------------------------------------------------------------

(defun c:QLTU (/ ss i ent ed etype p1 p2 txt del-cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq del-cnt 0)
  (setq ss (ssget "X" '((0 . "LINE,TEXT,MTEXT"))))
  (if ss
    (progn
      (setq i 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) etype (cdr (assoc 0 ed)))
        (cond
          ((= etype "LINE")
           (setq p1 (cdr (assoc 10 ed)) p2 (cdr (assoc 11 ed)))
           (if (< (distance p1 p2) 1e-4)
             (progn (entdel ent) (setq del-cnt (1+ del-cnt)))
           )
          )
          ((or (= etype "TEXT") (= etype "MTEXT"))
           (setq txt (hvac:str-trim (cdr (assoc 1 ed))))
           (if (= (strlen txt) 0)
             (progn (entdel ent) (setq del-cnt (1+ del-cnt)))
           )
          )
        )
        (setq i (1+ i))
      )
    )
  )
  (if (and command-s (= (type command-s) 'SUBR))
    (command-s "_.PURGE" "_A" "*" "_N")
    (command "_.PURGE" "_A" "*" "_N")
  )
  (princ (strcat "\n[QLTU] 深度清图完成: 清理 " (itoa del-cnt) " 个零长线/空文字，并执行全量 PURGE。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 62~66: 图层快捷控制工具组 (TCGB 关闭 / TCGD 孤立 / TCKQ 全开解锁 / TCJD 冻结 / TCCZ 仅显暖通)
;; ----------------------------------------------------------------------------

(defun hvac:set-layer-on (lname on-flag / le ed c)
  (if (setq le (tblobjname "LAYER" lname))
    (progn
      (setq ed (entget le) c (abs (cdr (assoc 62 ed))))
      (entmod (subst (cons 62 (if on-flag c (- c))) (assoc 62 ed) ed))
    )
  )
)

(defun c:TCGB (/ pick lname)
  ;; 点选关闭所在图层
  (hvac:begin-cmd)
  (while (setq pick (entsel "\n点选要关闭的图层上的对象 [回车结束]: "))
    (setq lname (cdr (assoc 8 (entget (car pick)))))
    (if (= (strcase lname) (strcase (getvar "CLAYER")))
      (princ (strcat "\n  -> 图层 " lname " 为当前图层，已跳过。"))
      (progn
        (hvac:set-layer-on lname nil)
        (princ (strcat "\n  -> 已关闭图层: " lname))
      )
    )
  )
  (hvac:end-cmd)
)

(defun c:TCGD (/ ss i keep-lays lname lay-rec)
  ;; 框选孤立图层 (仅保留选中对象的图层)
  (hvac:begin-cmd)
  (princ "\n请选择要保留孤立显示的对象: ")
  (setq ss (ssget))
  (if ss
    (progn
      (setq keep-lays nil i 0)
      (while (< i (sslength ss))
        (setq lname (strcase (cdr (assoc 8 (entget (ssname ss i))))))
        (if (not (member lname keep-lays)) (setq keep-lays (cons lname keep-lays)))
        (setq i (1+ i))
      )
      (setq lay-rec (tblnext "LAYER" T))
      (while lay-rec
        (setq lname (cdr (assoc 2 lay-rec)))
        (hvac:set-layer-on lname (not (null (member (strcase lname) keep-lays))))
        (setq lay-rec (tblnext "LAYER"))
      )
      (princ (strcat "\n[TCGD] 已孤立保留 " (itoa (length keep-lays)) " 个图层。输入 TCKQ 恢复全开。"))
    )
  )
  (hvac:end-cmd)
)

(defun c:TCKQ (/ lay-rec lname le ed flg c cnt)
  ;; 全开、解冻并解锁所有图层
  (hvac:begin-cmd)
  (setq lay-rec (tblnext "LAYER" T) cnt 0)
  (while lay-rec
    (setq lname (cdr (assoc 2 lay-rec)))
    (if (setq le (tblobjname "LAYER" lname))
      (progn
        (setq ed (entget le) c (abs (cdr (assoc 62 ed))) flg (cdr (assoc 70 ed)))
        (setq ed (subst (cons 62 c) (assoc 62 ed) ed))
        ;; 清除冻结位(1)和锁定位(4)
        (setq ed (subst (cons 70 (logand flg (~ 5))) (assoc 70 ed) ed))
        (entmod ed)
        (setq cnt (1+ cnt))
      )
    )
    (setq lay-rec (tblnext "LAYER"))
  )
  (princ (strcat "\n[TCKQ] 已打开并解锁全部 " (itoa cnt) " 个图层。"))
  (hvac:end-cmd)
)

(defun c:TCJD (/ pick lname le ed flg)
  ;; 点选冻结图层
  (hvac:begin-cmd)
  (while (setq pick (entsel "\n点选要冻结的图层上的对象 [回车结束]: "))
    (setq lname (cdr (assoc 8 (entget (car pick)))))
    (if (= (strcase lname) (strcase (getvar "CLAYER")))
      (princ (strcat "\n  -> 图层 " lname " 为当前图层，不能冻结。"))
      (if (setq le (tblobjname "LAYER" lname))
        (progn
          (setq ed (entget le) flg (cdr (assoc 70 ed)))
          (entmod (subst (cons 70 (logior flg 1)) (assoc 70 ed) ed))
          (princ (strcat "\n  -> 已冻结图层: " lname))
        )
      )
    )
  )
  (hvac:end-cmd)
)

(defun c:TCCZ (/ lay-rec lname cnt)
  ;; 一键仅显示暖通专业图层 (H-*)
  (hvac:begin-cmd)
  (setq lay-rec (tblnext "LAYER" T) cnt 0)
  (while lay-rec
    (setq lname (cdr (assoc 2 lay-rec)))
    (if (wcmatch (strcase lname) "H-*")
      (progn (hvac:set-layer-on lname T) (setq cnt (1+ cnt)))
      (hvac:set-layer-on lname nil)
    )
    (setq lay-rec (tblnext "LAYER"))
  )
  (princ (strcat "\n[TCCZ] 已仅显示 " (itoa cnt) " 个暖通专业图层 (H-*)。输入 TCKQ 恢复全部显示。"))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 67: WZJS - 图面数字文字批量求和 / 加减 / 乘除系数
;; ----------------------------------------------------------------------------

(defun c:WZJS (/ mode ss val i ent ed raw s num tot cnt pt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Sum Add Mul")
  (setq mode (getkword "\n文字数值批量计算 [求和(Sum)/批量加减(Add)/批量乘系数(Mul)] <Sum>: "))
  (if (null mode) (setq mode "Sum"))
  (if (member mode '("Add" "Mul"))
    (setq val (cond ((getreal (if (= mode "Add") "\n输入加减偏移值(如 +100 或 -50) <0>: " "\n输入乘法系数(如 1.1 或 0.85) <1.0>: ")))
                    (if (= mode "Add") 0.0 1.0)))
  )
  (princ "\n请框选包含数字的 TEXT 文字: ")
  (setq ss (ssget '((0 . "TEXT"))))
  (if ss
    (progn
      (setq i 0 tot 0.0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) raw (hvac:str-trim (cdr (assoc 1 ed))))
        (if (hvac:str-is-num-p raw)
          (progn
            (setq num (atof raw) cnt (1+ cnt))
            (cond
              ((= mode "Sum") (setq tot (+ tot num)))
              ((= mode "Add")
               (entmod (subst (cons 1 (hvac:num-str (+ num val) 2)) (assoc 1 ed) ed))
              )
              ((= mode "Mul")
               (entmod (subst (cons 1 (hvac:num-str (* num val) 2)) (assoc 1 ed) ed))
              )
            )
          )
        )
        (setq i (1+ i))
      )
      (if (= mode "Sum")
        (progn
          (princ (strcat "\n[WZJS] 选中 " (itoa cnt) " 个数字文字，合计总和 = " (hvac:num-str tot 2)))
          (if (setq pt (getpoint "\n点选位置放置合计数值 [回车跳过]: "))
            (hvac:make-text (hvac:3d0 pt) (hvac:num-str tot 2) (hvac:th) 0.0
                            (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18) "L" nil)
          )
        )
        (princ (strcat "\n[WZJS] 已批量更新 " (itoa cnt) " 个数字文字。"))
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 68: TKCR - 国标图框插入 (A0/A1/A2/A3/A1+1/4) 与施工图目录生成
;; ----------------------------------------------------------------------------

(defun c:TKCR (/ mode sz-key sizes sz w h pt sc x0 y0 lay ann-lay m-l m-o tb-w tb-h
                 proj-name dwg-title dwg-no)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "Frame Catalog")
  (setq mode (getkword "\n布图工具 [插入国标标准图框(Frame)/生成暖通图纸目录表(Catalog)] <Frame>: "))
  (if (null mode) (setq mode "Frame"))
  (setq lay (hvac:ensure-layer "H-TABLE" 7 "Continuous" 25)
        ann-lay (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18))
  (if (= mode "Catalog")
    (progn
      (setq pt (getpoint "\n指定图纸目录表插入点: "))
      (if pt
        (hvac:draw-table pt "暖通空调专业施工图纸目录"
          '("序号" "图号" "图纸名称" "图幅" "比例" "备注")
          '(12 22 60 16 18 22)
          '(
            ("1" "NT-01" "暖通空调设计与施工总说明及主要设备材料表" "A1" "-" "必出")
            ("2" "NT-02" "地下室通风及防排烟平面图" "A1" "1:100" "")
            ("3" "NT-03" "首层空调及通风平面图" "A1" "1:100" "")
            ("4" "NT-04" "标准层空调及通风平面图" "A1" "1:100" "")
            ("5" "NT-05" "制冷机房/空调机房大样及水系统原理图" "A1" "1:50" "")
            ("6" "NT-06" "防烟排烟及空调水立管系统图" "A1" "示意" "")
          )
          "H-TABLE")
      )
      (princ "\n[TKCR] 暖通图纸目录表已生成。")
    )
    (progn
      (initget "A0 A1 A1L A2 A3")
      (setq sz-key (getkword "\n选择国标图幅 [A0(1189x841)/A1(841x594)/A1加长(A1L:1051x594)/A2(594x420)/A3(420x297)] <A1>: "))
      (if (null sz-key) (setq sz-key "A1"))
      (setq sizes '(("A0" . (1189.0 841.0)) ("A1" . (841.0 594.0))
                    ("A1L" . (1051.0 594.0)) ("A2" . (594.0 420.0)) ("A3" . (420.0 297.0))))
      (setq sz (cdr (assoc sz-key sizes)))
      (setq sc (float *hvac-scale*))
      (setq w (* (car sz) sc) h (* (cadr sz) sc))
      (setq proj-name (getstring T "\n工程名称 <XX建筑暖通空调工程>: "))
      (if (= proj-name "") (setq proj-name "XX建筑暖通空调工程"))
      (setq dwg-title (getstring T "\n图纸名称 <标准层空调通风平面图>: "))
      (if (= dwg-title "") (setq dwg-title "标准层空调通风平面图"))
      (setq dwg-no (getstring "\n图号 <NT-01>: "))
      (if (= dwg-no "") (setq dwg-no "NT-01"))
      (setq pt (getpoint "\n指定图框左下角插入点: "))
      (if pt
        (progn
          (setq x0 (car pt) y0 (cadr pt))
          (setq m-l (* 25.0 sc) m-o (* 10.0 sc)) ;; GB/T 14689 装订边25mm, 其余10mm
          ;; 外图幅细线 + 内图框粗线
          (hvac:make-rect (list x0 y0) (list (+ x0 w) (+ y0 h)) lay 0.0 nil)
          (hvac:make-rect (list (+ x0 m-l) (+ y0 m-o))
                          (list (- (+ x0 w) m-o) (- (+ y0 h) m-o))
                          lay (* 0.7 sc) nil)
          ;; 右下角设计院标准标题栏 (180mm x 56mm)
          (setq tb-w (* 180.0 sc) tb-h (* 56.0 sc))
          (hvac:make-rect (list (- (+ x0 w) m-o tb-w) (+ y0 m-o))
                          (list (- (+ x0 w) m-o) (+ y0 m-o tb-h))
                          lay (* 0.4 sc) nil)
          ;; 标题栏内部横分隔线
          (hvac:make-line (list (- (+ x0 w) m-o tb-w) (+ y0 m-o (* 36.0 sc)))
                          (list (- (+ x0 w) m-o) (+ y0 m-o (* 36.0 sc))) lay nil)
          (hvac:make-line (list (- (+ x0 w) m-o tb-w) (+ y0 m-o (* 18.0 sc)))
                          (list (- (+ x0 w) m-o) (+ y0 m-o (* 18.0 sc))) lay nil)
          ;; 标题栏文字
          (hvac:make-text (list (- (+ x0 w) m-o (* 0.5 tb-w)) (+ y0 m-o (* 46.0 sc)))
                          proj-name (* 4.5 sc) 0.0 ann-lay "MC" nil)
          (hvac:make-text (list (- (+ x0 w) m-o (* 0.5 tb-w)) (+ y0 m-o (* 27.0 sc)))
                          dwg-title (* 4.2 sc) 0.0 ann-lay "MC" nil)
          (hvac:make-text (list (- (+ x0 w) m-o (* 0.5 tb-w)) (+ y0 m-o (* 9.0 sc)))
                          (strcat "专业:暖通   比例 1:" (itoa (fix sc)) "   图号:" dwg-no "   图幅:" sz-key)
                          (* 3.0 sc) 0.0 ann-lay "MC" nil)
          (princ (strcat "\n[TKCR] 已插入 " sz-key " 国标图框 (比例 1:" (itoa (fix sc)) ")。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

(princ)
