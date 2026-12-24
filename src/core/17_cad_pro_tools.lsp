;;; ============================================================================
;;; HVACPro - 17_cad_pro_tools.lsp
;;; 设计院高频 CAD 通用效率工具套件 (对标源泉建筑 / 董师傅 / 浩辰日常效率命令)
;;; 命令(12个): PLHB, WZSH, WZZG, WZTZ, MJLE, KBTJ, KTH, TXJX, SYBX, BLTZ, TCGL, HVHELP
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 命令 126: PLHB - 直线/圆弧/多段线智能合并为连续多段线 (PEDIT 封装)
;; ----------------------------------------------------------------------------

(defun c:PLHB (/ ss fuzz old-pa)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请选择需要连接合并的直线、圆弧或多段线: ")
  (setq ss (ssget '((0 . "LINE,ARC,LWPOLYLINE"))))
  (if ss
    (progn
      (setq fuzz (cond ((getreal "\n输入端点容差距离(mm) <10>: ")) (10.0)))
      (setq old-pa (getvar "PEDITACCEPT"))
      (if old-pa (setvar "PEDITACCEPT" 1))
      (if (and command-s (= (type command-s) 'SUBR))
        (command-s "_.PEDIT" "_M" ss "" "_J" fuzz "")
        (command   "_.PEDIT" "_M" ss "" "_J" fuzz "")
      )
      (if old-pa (setvar "PEDITACCEPT" old-pa))
      (princ "\n[PLHB] 已执行多段线智能合并。")
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 127: WZSH - 暖通文字格式刷 (复制字体样式、字高、图层、宽高比与颜色)
;; ----------------------------------------------------------------------------

(defun c:WZSH (/ src ed-s h-s st-s lay-s wf-s ss i ent ed cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq src (car (entsel "\n请点选源文字 (TEXT/MTEXT): ")))
  (if (and src (member (cdr (assoc 0 (entget src))) '("TEXT" "MTEXT")))
    (progn
      (setq ed-s (entget src)
            h-s  (cdr (assoc 40 ed-s))
            st-s (cdr (assoc 7 ed-s))
            lay-s (cdr (assoc 8 ed-s))
            wf-s (cdr (assoc 41 ed-s)))
      (princ "\n请框选需要刷格式的目标文字: ")
      (setq ss (ssget '((0 . "TEXT,MTEXT"))))
      (setq cnt 0)
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) ed (entget ent))
            (if h-s  (setq ed (subst (cons 40 h-s)  (assoc 40 ed) ed)))
            (if st-s (setq ed (subst (cons 7 st-s)  (assoc 7 ed) ed)))
            (if lay-s (setq ed (subst (cons 8 lay-s) (assoc 8 ed) ed)))
            (if (and wf-s (= (cdr (assoc 0 ed)) "TEXT") (assoc 41 ed))
              (setq ed (subst (cons 41 wf-s) (assoc 41 ed) ed))
            )
            (entmod ed)
            (setq cnt (1+ cnt) i (1+ i))
          )
        )
      )
      (princ (strcat "\n[WZSH] 已将源文字格式统一应用到 " (itoa cnt) " 个目标文字。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 128: WZZG - 批量修改文字字高与宽度因子
;; ----------------------------------------------------------------------------

(defun c:WZZG (/ ss new-h new-w i ent ed cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选需要统一字高的文字: ")
  (setq ss (ssget '((0 . "TEXT,MTEXT"))))
  (if ss
    (progn
      (setq new-h (cond ((getreal (strcat "\n输入目标字高(模型空间mm) <" (hvac:num-str (hvac:th) 0) ">: "))) ((hvac:th))))
      (setq new-w (cond ((getreal "\n输入宽高比因子 (0=保持不变, 国标常取0.75) <0.75>: ")) (0.75)))
      (setq i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent))
        (if (> new-h 0.0)
          (setq ed (subst (cons 40 new-h) (assoc 40 ed) ed))
        )
        (if (and (> new-w 0.0) (= (cdr (assoc 0 ed)) "TEXT") (assoc 41 ed))
          (setq ed (subst (cons 41 new-w) (assoc 41 ed) ed))
        )
        (entmod ed)
        (setq cnt (1+ cnt) i (1+ i))
      )
      (princ (strcat "\n[WZZG] 已批量修改 " (itoa cnt) " 个文字的字高为 " (hvac:num-str new-h 1) "。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 129: WZTZ - 框选文字批量查找替换 (支持中英文、管径、标高批量改名)
;; ----------------------------------------------------------------------------

(defun c:WZTZ (/ ss find-s rep-s i ent ed txt new-txt cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选需要批量替换文字的对象: ")
  (setq ss (ssget '((0 . "TEXT,MTEXT"))))
  (if ss
    (progn
      (setq find-s (getstring T "\n请输入要查找的旧字符串: "))
      (if (and find-s (> (strlen find-s) 0))
        (progn
          (setq rep-s (getstring T "\n请输入要替换的新字符串 (回车清空): "))
          (if (null rep-s) (setq rep-s ""))
          (setq i 0 cnt 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) ed (entget ent))
            (setq txt (cdr (assoc 1 ed)))
            (if (and txt (hvac:str-pos find-s txt))
              (progn
                (setq new-txt (hvac:str-replace find-s rep-s txt))
                (entmod (subst (cons 1 new-txt) (assoc 1 ed) ed))
                (setq cnt (1+ cnt))
              )
            )
            (setq i (1+ i))
          )
          (princ (strcat "\n[WZTZ] 已在 " (itoa cnt) " 个文字中将 \"" find-s "\" 替换为 \"" rep-s "\"。"))
        )
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 130: MJLE - 闭合区域面积快速累加与图面汇总标注 (防烟分区/空调面积统计利器)
;; ----------------------------------------------------------------------------

(defun c:MJLE (/ ss i ent a-m2 tot-m2 cen pt cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选需要统计并标注面积的闭合多段线或圆: ")
  (setq ss (ssget '((0 . "LWPOLYLINE,CIRCLE"))))
  (if ss
    (progn
      (hvac:ensure-layer "H-ANNO" 7 "Continuous" 18)
      (setq i 0 tot-m2 0.0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i))
        (setq a-m2 (/ (hvac:ent-area ent) 1000000.0))
        (if (> a-m2 0.01)
          (progn
            (setq tot-m2 (+ tot-m2 a-m2) cnt (1+ cnt))
            (setq cen (if (= (cdr (assoc 0 (entget ent))) "CIRCLE")
                        (cdr (assoc 10 (entget ent)))
                        (hvac:poly-centroid (hvac:lwpoly-verts ent))))
            (hvac:make-text cen (strcat "A=" (hvac:num-str a-m2 1) "m2") (* 0.85 (hvac:th)) 0.0 "H-ANNO" "MC" nil)
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[MJLE] 共统计 " (itoa cnt) " 个区域，累计总面积 = " (hvac:num-str tot-m2 2) " m2。"))
      (if (setq pt (getpoint "\n指定总面积汇总标注点 [回车跳过]: "))
        (hvac:make-text pt (strcat "合计面积(" (itoa cnt) "区): " (hvac:num-str tot-m2 2) " m2")
                        (* 1.1 (hvac:th)) 0.0 "H-ANNO" "L" nil)
      )
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 131: KBTJ - 图块(INSERT)数量一键分类统计生成 CAD 表格 + CSV 导出
;; ----------------------------------------------------------------------------

(defun c:KBTJ (/ ss i ent bname stats pair keys k rows tot pt csv-f)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选需要统计数量的图块 (INSERT) [直接回车统计全图]: ")
  (setq ss (ssget '((0 . "INSERT"))))
  (if (null ss) (setq ss (ssget "X" '((0 . "INSERT")))))
  (if ss
    (progn
      (setq stats nil i 0 tot 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i))
        (setq bname (cdr (assoc 2 (entget ent))))
        (if (and bname (/= (substr bname 1 1) "*"))
          (progn
            (setq pair (assoc bname stats))
            (if pair
              (setq stats (hvac:alist-set bname (1+ (cdr pair)) stats))
              (setq stats (cons (cons bname 1) stats))
            )
            (setq tot (1+ tot))
          )
        )
        (setq i (1+ i))
      )
      (setq keys (hvac:sort-strings (mapcar 'car stats)) rows nil)
      (foreach k keys
        (setq rows (cons (list k (itoa (cdr (assoc k stats))) "个/套") rows))
      )
      (setq rows (reverse rows))
      (setq rows (append rows (list (list "合计" (itoa tot) "个/套"))))
      (princ (strcat "\n[KBTJ] 共统计 " (itoa (length keys)) " 种图块，总计 " (itoa tot) " 个。"))
      (if (setq pt (getpoint "\n指定图块数量统计表插入点 [回车跳过]: "))
        (hvac:draw-table pt "暖通图块数量统计表" '("图块名称" "数量" "单位") '(42 18 16) rows "H-TABLE")
      )
      (setq csv-f (getfiled "导出图块统计表 (CSV) [取消跳过]" "HVACPro_图块统计表.csv" "csv" 1))
      (if csv-f (hvac:write-csv csv-f '("图块名称" "数量" "单位") rows))
    )
    (princ "\n[KBTJ] 未选中任何图块。")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 132: KTH - 图块批量替换 (支持框选替换或全图同类替换，保留位置/转角/比例)
;; ----------------------------------------------------------------------------

(defun c:KTH (/ dst-ent src-ent old-name new-name mode ss i ent ed cnt skip-att)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq dst-ent (car (entsel "\n请点选作为替换模板的新图块: ")))
  (if (and dst-ent (= (cdr (assoc 0 (entget dst-ent))) "INSERT"))
    (progn
      (setq new-name (cdr (assoc 2 (entget dst-ent))))
      (initget "Select All")
      (setq mode (getkword "\n替换范围 [框选目标图块(Select)/全图按同类图块一键替换(All)] <Select>: "))
      (if (= mode "All")
        (progn
          (setq src-ent (car (entsel "\n请点选一个要被全图替换的旧图块样例: ")))
          (if (and src-ent (= (cdr (assoc 0 (entget src-ent))) "INSERT"))
            (progn
              (setq old-name (cdr (assoc 2 (entget src-ent))))
              (setq ss (ssget "X" (list '(0 . "INSERT") (cons 2 old-name))))
            )
          )
        )
        (progn
          (princ (strcat "\n已选定目标图块 [" new-name "]，请框选需要被替换的旧图块: "))
          (setq ss (ssget '((0 . "INSERT"))))
        )
      )
      (setq cnt 0 skip-att 0)
      (if ss
        (progn
          (setq i 0)
          (while (< i (sslength ss))
            (setq ent (ssname ss i) ed (entget ent))
            (if (/= (cdr (assoc 2 ed)) new-name)
              (if (= (cdr (assoc 66 ed)) 1)
                (setq skip-att (1+ skip-att))
                (if (entmod (subst (cons 2 new-name) (assoc 2 ed) ed))
                  (setq cnt (1+ cnt))
                )
              )
            )
            (setq i (1+ i))
          )
        )
      )
      (princ (strcat "\n[KTH] 已将 " (itoa cnt) " 个图块批量替换为 [" new-name "]，原位置/转角/比例均已保留。"
                     (if (> skip-att 0) (strcat " (跳过 " (itoa skip-att) " 个带属性图块以防属性损坏)") "")))
    )
    (princ "\n[KTH] 请点选有效的 INSERT 图块。")
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 133: TXJX - 水管/风管单线转角一键零半径直角清理 (FILLET R=0 连续模式)
;; ----------------------------------------------------------------------------

(defun c:TXJX (/ e1 e2 old-rad)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (setq old-rad (getvar "FILLETRAD"))
  (setvar "FILLETRAD" 0.0)
  (while (and (setq e1 (entsel "\n请点选第1条管线 [回车结束]: "))
              (setq e2 (entsel "\n请点选第2条相交管线: ")))
    (hvac:osnap-off)
    (if (and command-s (= (type command-s) 'SUBR))
      (command-s "_.FILLET" e1 e2)
      (command   "_.FILLET" e1 e2)
    )
    (hvac:osnap-restore)
  )
  (if old-rad (setvar "FILLETRAD" old-rad))
  (princ "\n[TXJX] 管线转角直角清理完成。")
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 134: SYBX - 审图回复云线框与审图修改编号标注 (红线闭环标注)
;; ----------------------------------------------------------------------------

(defun c:SYBX (/ p1 p2 x1 y1 x2 y2 w h n-x n-y pts i dx dy tag th)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (hvac:ensure-layer "H-AUDIT" 1 "Continuous" 35)
  (setq p1 (getpoint "\n指定审图修改云线区域左下角: "))
  (if p1 (setq p2 (getcorner p1 "\n指定审图修改云线区域右上角: ")))
  (if (and p1 p2)
    (progn
      (setq tag (getstring T "\n输入审图修改编号或简述 <审改-01>: "))
      (if (or (null tag) (= tag "")) (setq tag "审改-01"))
      (setq x1 (min (car p1) (car p2)) x2 (max (car p1) (car p2))
            y1 (min (cadr p1) (cadr p2)) y2 (max (cadr p1) (cadr p2))
            w (- x2 x1) h (- y2 y1))
      (setq n-x (max 3 (hvac:round (/ w (* 10.0 (float *hvac-scale*)))))
            n-y (max 2 (hvac:round (/ h (* 10.0 (float *hvac-scale*)))))
            dx (/ w (float n-x)) dy (/ h (float n-y))
            pts nil)
      (setq i 0)
      (while (< i n-x) (setq pts (cons (cons (list (+ x1 (* i dx)) y1) -0.52) pts) i (1+ i)))
      (setq i 0)
      (while (< i n-y) (setq pts (cons (cons (list x2 (+ y1 (* i dy))) -0.52) pts) i (1+ i)))
      (setq i 0)
      (while (< i n-x) (setq pts (cons (cons (list (- x2 (* i dx)) y2) -0.52) pts) i (1+ i)))
      (setq i 0)
      (while (< i n-y) (setq pts (cons (cons (list x1 (- y2 (* i dy))) -0.52) pts) i (1+ i)))
      (hvac:make-lwpoly-bulge (reverse pts) T "H-AUDIT" (* 0.35 (float *hvac-scale*)) nil)
      (setq th (hvac:th))
      (hvac:make-lwpoly (list (list x1 (+ y2 (* 0.4 th)))
                              (list (+ x1 (* 2.8 th)) (+ y2 (* 0.4 th)))
                              (list (+ x1 (* 1.4 th)) (+ y2 (* 2.8 th))))
                        T "H-AUDIT" (* 0.25 (float *hvac-scale*)) nil)
      (hvac:make-text (list (+ x1 (* 3.2 th)) (+ y2 (* 0.9 th))) tag (* 0.9 th) 0.0 "H-AUDIT" "L" nil)
      (princ (strcat "\n[SYBX] 已绘制审图修订云线与标记: " tag))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 135: BLTZ - 多对象原地各自独立缩放或旋转 (纯 entmod 实现，零捕捉偏移!)
;; ----------------------------------------------------------------------------

(defun c:BLTZ (/ ss mode val rad i ent ed etype cur-r sx sy sz cnt)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (princ "\n请框选需要原地独立缩放/旋转的图块、圆或文字: ")
  (setq ss (ssget '((0 . "INSERT,CIRCLE,TEXT,MTEXT"))))
  (if ss
    (progn
      (initget "Scale Rotate")
      (setq mode (getkword "\n选择变换方式 [原地缩放(Scale)/原地旋转(Rotate)] <Scale>: "))
      (if (null mode) (setq mode "Scale"))
      (if (= mode "Scale")
        (setq val (max 0.05 (cond ((getreal "\n输入原地缩放比例因子 <1.2>: ")) (1.2))))
        (setq val (cond ((getreal "\n输入原地逆时针旋转角度(度) <90>: ")) (90.0))
              rad (hvac:deg2rad val))
      )
      (setq i 0 cnt 0)
      (while (< i (sslength ss))
        (setq ent (ssname ss i) ed (entget ent) etype (cdr (assoc 0 ed)))
        (if (= mode "Scale")
          (cond
            ((= etype "CIRCLE")
             (setq ed (subst (cons 40 (* (cdr (assoc 40 ed)) val)) (assoc 40 ed) ed))
             (entmod ed) (setq cnt (1+ cnt))
            )
            ((or (= etype "TEXT") (= etype "MTEXT"))
             (setq ed (subst (cons 40 (* (cdr (assoc 40 ed)) val)) (assoc 40 ed) ed))
             (entmod ed) (setq cnt (1+ cnt))
            )
            ((= etype "INSERT")
             (setq sx (if (assoc 41 ed) (cdr (assoc 41 ed)) 1.0)
                   sy (if (assoc 42 ed) (cdr (assoc 42 ed)) 1.0)
                   sz (if (assoc 43 ed) (cdr (assoc 43 ed)) 1.0))
             (setq ed (subst (cons 41 (* sx val)) (assoc 41 ed) ed))
             (setq ed (subst (cons 42 (* sy val)) (assoc 42 ed) ed))
             (setq ed (subst (cons 43 (* sz val)) (assoc 43 ed) ed))
             (entmod ed) (setq cnt (1+ cnt))
            )
          )
          ;; 原地旋转 (纯 DXF 组码 50 旋转，不触发 OSNAP)
          (cond
            ((member etype '("INSERT" "TEXT" "MTEXT"))
             (setq cur-r (if (assoc 50 ed) (cdr (assoc 50 ed)) 0.0))
             (if (assoc 50 ed)
               (setq ed (subst (cons 50 (hvac:norm-ang (+ cur-r rad))) (assoc 50 ed) ed))
               (setq ed (append ed (list (cons 50 (hvac:norm-ang rad)))))
             )
             ;; MTEXT 清除组码 11 方向向量以便 50 生效
             (if (= etype "MTEXT") (setq ed (hvac:remove-group 11 ed)))
             (entmod ed) (setq cnt (1+ cnt))
            )
            ((= etype "CIRCLE")
             (setq cnt (1+ cnt))
            )
          )
        )
        (setq i (1+ i))
      )
      (princ (strcat "\n[BLTZ] 已对 " (itoa cnt) " 个图元完成原地独立" (if (= mode "Scale") "缩放" "旋转") "(零捕捉偏移)。"))
    )
  )
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 136: TCGL - 暖通系统分专业图层极速切换 (纯 entmod 实现，不卡顿不弹窗!)
;; ----------------------------------------------------------------------------

(defun c:TCGL (/ mode tbl lname keep cur-lay)
  (hvac:init-defaults)
  (hvac:begin-cmd)
  (initget "All Duct Pipe Smoke Equip")
  (setq mode (getkword "\n图层视图方案 [全开(All)/仅风系统(Duct)/仅水系统(Pipe)/仅防排烟(Smoke)/仅设备标注(Equip)] <All>: "))
  (if (null mode) (setq mode "All"))
  (setq cur-lay (strcase (getvar "CLAYER")))
  (setq tbl (tblnext "LAYER" T))
  (while tbl
    (setq lname (cdr (assoc 2 tbl)))
    (setq keep
      (cond
        ((= mode "All")   T)
        ((= (strcase lname) cur-lay) T) ;; 当前层保持开启避免 AutoCAD 警告
        ((= mode "Duct")  (or (hvac:str-pos "H-DUCT" (strcase lname)) (hvac:str-pos "H-DIFF" (strcase lname)) (hvac:str-pos "H-ANNO" (strcase lname)) (= (strcase lname) "0")))
        ((= mode "Pipe")  (or (hvac:str-pos "H-PIPE" (strcase lname)) (hvac:str-pos "H-VALVE" (strcase lname)) (hvac:str-pos "H-RAD" (strcase lname)) (hvac:str-pos "H-ANNO" (strcase lname)) (= (strcase lname) "0")))
        ((= mode "Smoke") (or (= (strcase lname) "H-DUCT-PY") (= (strcase lname) "H-DUCT-BF") (= (strcase lname) "H-DUCT-JY") (= (strcase lname) "H-VALVE") (= (strcase lname) "H-ANNO") (= (strcase lname) "0")))
        ((= mode "Equip") (or (= (strcase lname) "H-EQUIP") (= (strcase lname) "H-TABLE") (= (strcase lname) "H-ANNO") (= (strcase lname) "0")))
        (T T)
      )
    )
    (hvac:set-layer-on lname keep)
    (setq tbl (tblnext "LAYER"))
  )
  (princ (strcat "\n[TCGL] 已极速切换至专业图层视图模式: " mode))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 命令 137: HVHELP - 一键打开离线中文交互式使用手册与快捷键速查表
;; ----------------------------------------------------------------------------

(defun c:HVHELP (/ root p1 p2 p3 found)
  (setq root (if *hvac-root* *hvac-root* ""))
  (setq p1 (strcat root "docs/HVACPro_Manual.html")
        p2 (strcat root "../../使用说明书_离线网页版.html")
        p3 (strcat root "../../快捷键速查表.txt"))
  (setq found
    (cond
      ((findfile p1) (findfile p1))
      ((findfile p2) (findfile p2))
      ((findfile p3) (findfile p3))
      (T nil)
    )
  )
  (if found
    (progn
      (startapp "explorer" found)
      (princ (strcat "\n[HVHELP] 已在默认浏览器打开 GeekLab 暖通社 v" *hvac-version* " 使用说明书: " found))
    )
    (progn
      (princ (strcat "\n[HVHELP] GeekLab 暖通社 v" *hvac-version* " 共内置 142 项暖通专业功能:"))
      (princ "\n  HVPANEL 呼出侧边常驻拖窗 | HV 打开内嵌面板 | HXTU 绘制矢量焓湿图 | HXSTUDIO 启动焓湿图工作站 | HVBLK 浏览463图库")
    )
  )
  (princ)
)

(princ)
