;;; ============================================================================
;;; GeekLab 暖通社 - 24_deepseek_cad_agent.lsp
;;; DeepSeek API 双向闭环 CAD 读图与自动画图引擎 (v6.0.0)
;;; 核心命令:
;;;   HVAISCAN - 扫描当前 CAD 图纸 (图层/图元统计/文字/图块/闭合房间) 输出 JSON 反馈给 DeepSeek
;;;   HVAIRUN  - 在单步 UNDO 事务内执行 DeepSeek 生成的 AutoLISP 绘图脚本并回传结果 JSON
;;;   HVAIECHO - 在 CAD 命令行回显 DeepSeek 执行摘要
;;;   DSDRAW   - CAD 命令行直接接管输入, 将自然语言发送给 DeepSeek 闭环读图画图
;;;   DSREAD   - 一键扫描当前图纸并同步上下文给 DeepSeek 智能终端
;;;   DSCFG    - 打开 DeepSeek API 配置与 Claude 风格暗色终端
;;; ============================================================================

;; ----------------------------------------------------------------------------
;; 1. IPC 共享路径与纯 AutoLISP JSON 转义工具
;; ----------------------------------------------------------------------------

(defun hvac:ai-temp-dir (/ d)
  (setq d (getenv "TEMP"))
  (if (or (null d) (= d "")) (setq d (getenv "TMP")))
  (if (or (null d) (= d "")) (setq d (getvar "TEMPPREFIX")))
  (if (or (null d) (= d "")) (setq d (if *hvac-root* *hvac-root* "")))
  (hvac:normalize-dir d)
)

(defun hvac:json-esc (s / str i len ch res)
  (if (null s)
    ""
    (progn
      (setq str (hvac:to-str s)
            i 1
            len (strlen str)
            res "")
      (while (<= i len)
        (setq ch (substr str i 1))
        (cond
          ((= ch "\\") (setq res (strcat res "\\\\")))
          ((= ch "\"") (setq res (strcat res "\\\"")))
          ((= ch "\n") (setq res (strcat res "\\n")))
          ((= ch "\r") (setq res (strcat res "")))
          ((= ch "\t") (setq res (strcat res "\\t")))
          (T           (setq res (strcat res ch)))
        )
        (setq i (1+ i))
      )
      res
    )
  )
)

(defun hvac:ai-record-ent (ent note / hd)
  (if ent
    (progn
      (setq *hvac-ai-created* (1+ (if *hvac-ai-created* *hvac-ai-created* 0)))
      (setq hd (cdr (assoc 5 (entget ent))))
      (if (and hd (< (length *hvac-ai-handles*) 60))
        (setq *hvac-ai-handles* (append *hvac-ai-handles* (list hd)))
      )
      (if (and note (/= note "") (< (length *hvac-ai-log*) 40))
        (setq *hvac-ai-log* (append *hvac-ai-log* (list note)))
      )
    )
  )
  ent
)

(defun hvac:ai-ensure-lay (lay / col lt)
  (if (or (null lay) (= lay "")) (setq lay "H-EQUIP"))
  (cond
    ((= lay "H-DUCT-SF")   (setq col 3 lt "CONTINUOUS"))
    ((= lay "H-DUCT-HF")   (setq col 4 lt "CONTINUOUS"))
    ((= lay "H-DUCT-PY")   (setq col 1 lt "CONTINUOUS"))
    ((= lay "H-PIPE-LDG")  (setq col 4 lt "CONTINUOUS"))
    ((= lay "H-PIPE-LDH")  (setq col 5 lt "DASHED"))
    ((= lay "H-PIPE-LN")   (setq col 6 lt "DASHDOT"))
    ((= lay "H-ROOM-AREA") (setq col 2 lt "CONTINUOUS"))
    ((= lay "H-ANNO")      (setq col 7 lt "CONTINUOUS"))
    ((= lay "H-EQUIP-CLR") (setq col 8 lt "DASHED"))
    (T                     (setq col 3 lt "CONTINUOUS"))
  )
  (hvac:ensure-layer lay col lt nil)
  lay
)

;; ----------------------------------------------------------------------------
;; 2. DeepSeek 专用高阶 CAD 绘图原语 API (纯 entmake / 无命令行卡死风险)
;; ----------------------------------------------------------------------------

(defun hvac:ai-line (x1 y1 x2 y2 lay / l ent)
  (setq l (hvac:ai-ensure-lay lay))
  (setq ent (hvac:make-line (list (float x1) (float y1) 0.0)
                            (list (float x2) (float y2) 0.0)
                            l nil))
  (hvac:ai-record-ent ent (strcat "LINE:" l))
)

(defun hvac:ai-rect (x1 y1 x2 y2 lay / l ent)
  (setq l (hvac:ai-ensure-lay lay))
  (setq ent (hvac:make-rect (list (float x1) (float y1))
                            (list (float x2) (float y2))
                            l 0.0 nil))
  (hvac:ai-record-ent ent (strcat "RECT:" l))
)

(defun hvac:ai-circle (cx cy r lay / l ent)
  (setq l (hvac:ai-ensure-lay lay))
  (setq ent (hvac:make-circle (list (float cx) (float cy) 0.0)
                              (max 1.0 (float r))
                              l nil))
  (hvac:ai-record-ent ent (strcat "CIRCLE:" l))
)

(defun hvac:ai-poly (pts closed lay / l ent)
  (setq l (hvac:ai-ensure-lay lay))
  (setq ent (hvac:make-lwpoly pts closed l 0.0 nil))
  (hvac:ai-record-ent ent (strcat "POLY:" l))
)

(defun hvac:ai-text (x y h txt lay / l th ent)
  (setq l (hvac:ai-ensure-lay (if (and lay (/= lay "")) lay "H-ANNO")))
  (setq th (if (and h (> (float h) 1.0)) (float h) (hvac:th)))
  (hvac:ensure-textstyle *hvac-textstyle*)
  (setq ent (hvac:make-text (list (float x) (float y) 0.0)
                            (hvac:to-str txt) th 0.0 l "MC" nil))
  (hvac:ai-record-ent ent (strcat "TEXT:" (hvac:to-str txt)))
)

(defun hvac:ai-duct (x1 y1 x2 y2 w lay lbl / l p1 p2 ang hw p1l p1r p2l p2r mid th)
  ;; 绘制双线暖通风管 + 虚线中心线 + 端头封口 + 自动文字标注
  (setq l (hvac:ai-ensure-lay (if (and lay (/= lay "")) lay "H-DUCT-SF")))
  (hvac:ai-ensure-lay "H-EQUIP-CLR")
  (setq p1 (list (float x1) (float y1))
        p2 (list (float x2) (float y2))
        ang (angle p1 p2)
        hw (* 0.5 (max 100.0 (float w)))
        p1l (polar p1 (+ ang (* 0.5 pi)) hw)
        p1r (polar p1 (- ang (* 0.5 pi)) hw)
        p2l (polar p2 (+ ang (* 0.5 pi)) hw)
        p2r (polar p2 (- ang (* 0.5 pi)) hw))
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p1l) (hvac:3d0 p2l) l nil) (strcat "DUCT:" (hvac:to-str lbl)))
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p1r) (hvac:3d0 p2r) l nil) nil)
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p1l) (hvac:3d0 p1r) l nil) nil)
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p2l) (hvac:3d0 p2r) l nil) nil)
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p1) (hvac:3d0 p2) "H-EQUIP-CLR" nil) nil)
  (if (and lbl (/= lbl ""))
    (progn
      (setq mid (hvac:midpt p1 p2)
            th (max 120.0 (* 0.32 hw)))
      (hvac:ai-text (car mid) (+ (cadr mid) hw (* 0.55 th)) th lbl "H-ANNO")
    )
  )
  T
)

(defun hvac:ai-pipe (x1 y1 x2 y2 lay lbl / l p1 p2 mid th)
  (setq l (hvac:ai-ensure-lay (if (and lay (/= lay "")) lay "H-PIPE-LDG")))
  (setq p1 (list (float x1) (float y1))
        p2 (list (float x2) (float y2)))
  (hvac:ai-record-ent (hvac:make-line (hvac:3d0 p1) (hvac:3d0 p2) l nil) (strcat "PIPE:" (hvac:to-str lbl)))
  (if (and lbl (/= lbl ""))
    (progn
      (setq mid (hvac:midpt p1 p2)
            th (max 120.0 (hvac:th)))
      (hvac:ai-text (car mid) (+ (cadr mid) (* 0.7 th)) th lbl "H-ANNO")
    )
  )
  T
)

(defun hvac:ai-room (x1 y1 x2 y2 rname / w h area cx cy th lbl)
  (hvac:ai-rect x1 y1 x2 y2 "H-ROOM-AREA")
  (setq w (abs (- (float x2) (float x1)))
        h (abs (- (float y2) (float y1)))
        area (/ (* w h) 1000000.0)
        cx (* 0.5 (+ (float x1) (float x2)))
        cy (* 0.5 (+ (float y1) (float y2)))
        th (max 180.0 (min 360.0 (* 0.04 (min w h))))
        lbl (strcat (if (and rname (/= rname "")) rname "ROOM")
                    " (" (hvac:num-str area 1) " m2)"))
  (hvac:ai-text cx cy th lbl "H-ANNO")
  T
)

(defun hvac:ai-find-block-rel (key / idx-path rows row found klow)
  ;; 先判断 key 本身是不是已知相对路径或绝对路径
  (cond
    ((findfile key) key)
    ((and *hvac-root* (findfile (strcat *hvac-root* "library/" key))) key)
    (T
     (setq idx-path (or (findfile (strcat *hvac-root* "library/" *hvac-encoding* "/block_index.csv"))
                        (findfile (strcat *hvac-root* "library/block_index.csv"))))
     (setq found nil klow (strcase key T))
     (if idx-path
       (progn
         (setq rows (hvac:read-csv idx-path))
         (foreach row (cdr rows)
           (if (and (null found) (>= (length row) 3))
             (if (or (hvac:str-ipos klow (nth 1 row))
                     (hvac:str-ipos klow (nth 2 row))
                     (if (>= (length row) 4) (hvac:str-ipos klow (nth 3 row)) nil))
               (setq found (nth 2 row))
             )
           )
         )
       )
     )
     found
    )
  )
)

(defun hvac:ai-block (key-or-path x y sc rot / rel ok ent)
  (setq rel (hvac:ai-find-block-rel key-or-path))
  (if rel
    (progn
      (setq ok (hvac:insert-dxf-file rel (list (float x) (float y) 0.0)
                                     (if (and sc (> (float sc) 0.0)) (float sc) 1.0)
                                     (if rot (float rot) 0.0)))
      (if ok
        (progn
          (setq ent (entlast))
          (hvac:ai-record-ent ent (strcat "BLOCK:" rel))
          T
        )
        (progn
          (setq *hvac-ai-err* (strcat *hvac-ai-err* "BLOCK_INSERT_FAIL:" rel "; "))
          nil
        )
      )
    )
    (progn
      (setq *hvac-ai-err* (strcat *hvac-ai-err* "BLOCK_NOT_FOUND:" key-or-path "; "))
      nil
    )
  )
)

(defun hvac:ai-insert-studio-dxf (x y sc / p ok)
  (setq p (strcat (hvac:ai-temp-dir) "geeklab_studio_insert.dxf"))
  (if (findfile p)
    (progn
      (setq ok (hvac:insert-dxf-file p (list (float x) (float y) 0.0)
                                     (if (and sc (> (float sc) 0.0)) (float sc) 1.0)
                                     0.0))
      (if ok
        (hvac:ai-record-ent (entlast) "STUDIO_DXF_INSERTED")
        (setq *hvac-ai-err* (strcat *hvac-ai-err* "STUDIO_DXF_FAIL; "))
      )
      ok
    )
    (progn
      (setq *hvac-ai-err* (strcat *hvac-ai-err* "STUDIO_DXF_MISSING; "))
      nil
    )
  )
)

;; ----------------------------------------------------------------------------
;; 3. 命令 HVAISCAN: 扫描当前图纸状态并写出 JSON 上下文给 DeepSeek API
;; ----------------------------------------------------------------------------

(defun c:HVAISCAN (/ tmp out-json out-done f ss n i ent ed etype lay
                     c-line c-poly c-circ c-text c-ins c-dim c-other
                     lays lay-rec ln lcol
                     texts blocks rooms bname bc cur-c
                     txt-s hd bb area pts cx cy
                     extmin extmax dwgname first-it)
  (hvac:init-defaults)
  (setq tmp (hvac:ai-temp-dir)
        out-json (strcat tmp "geeklab_cad_ctx.json")
        out-done (strcat tmp "geeklab_cad_ctx.done"))
  ;; 收集图层列表 (最多 60 个)
  (setq lays nil
        lay-rec (tblnext "LAYER" T))
  (while (and lay-rec (< (length lays) 60))
    (setq ln (cdr (assoc 2 lay-rec))
          lcol (cdr (assoc 62 lay-rec)))
    (if ln (setq lays (append lays (list (cons ln (if lcol lcol 7))))))
    (setq lay-rec (tblnext "LAYER"))
  )
  ;; 扫描模型空间图元
  (setq c-line 0 c-poly 0 c-circ 0 c-text 0 c-ins 0 c-dim 0 c-other 0
        texts nil blocks nil rooms nil)
  (setq ss (ssget "_X"))
  (if ss
    (progn
      (setq n (sslength ss) i 0)
      (while (< i n)
        (setq ent (ssname ss i)
              ed (entget ent)
              etype (cdr (assoc 0 ed))
              lay (cdr (assoc 8 ed))
              hd (cdr (assoc 5 ed)))
        (cond
          ((= etype "LINE")
           (setq c-line (1+ c-line)))
          ((or (= etype "LWPOLYLINE") (= etype "POLYLINE"))
           (setq c-poly (1+ c-poly))
           (if (and (< (length rooms) 50) (hvac:ent-closed-p ent))
             (progn
               (setq area (/ (hvac:ent-area ent) 1000000.0)
                     bb (hvac:ent-bbox ent))
               (if (and (> area 1.0) bb)
                 (setq rooms (append rooms (list (list hd lay area bb))))
               )
             )
           ))
          ((or (= etype "CIRCLE") (= etype "ARC"))
           (setq c-circ (1+ c-circ)))
          ((or (= etype "TEXT") (= etype "MTEXT"))
           (setq c-text (1+ c-text))
           (if (< (length texts) 120)
             (progn
               (setq txt-s (hvac:str-trim (hvac:ent-text-str ent))
                     bb (hvac:ent-bbox ent))
               (if (and (> (strlen txt-s) 0) bb)
                 (progn
                   (setq cx (* 0.5 (+ (caar bb) (caadr bb)))
                         cy (* 0.5 (+ (cadar bb) (cadadr bb))))
                   (setq texts (append texts (list (list hd lay cx cy txt-s))))
                 )
               )
             )
           ))
          ((= etype "INSERT")
           (setq c-ins (1+ c-ins))
           (setq bname (cdr (assoc 2 ed)))
           (if bname
             (progn
               (setq cur-c (hvac:alist-get bname blocks 0))
               (setq blocks (hvac:alist-set bname (1+ cur-c) blocks))
             )
           ))
          ((= etype "DIMENSION")
           (setq c-dim (1+ c-dim)))
          (T
           (setq c-other (1+ c-other)))
        )
        (setq i (1+ i))
      )
    )
    (setq n 0)
  )
  (setq extmin (getvar "EXTMIN")
        extmax (getvar "EXTMAX")
        dwgname (getvar "DWGNAME"))
  (if (null extmin) (setq extmin '(0.0 0.0 0.0)))
  (if (null extmax) (setq extmax '(0.0 0.0 0.0)))
  (if (null dwgname) (setq dwgname "Drawing1.dwg"))

  (setq f (open out-json "w"))
  (if f
    (progn
      (write-line "{" f)
      (write-line (strcat "  \"drawing\": \"" (hvac:json-esc dwgname) "\",") f)
      (write-line (strcat "  \"scale\": " (hvac:num-str *hvac-scale* 1) ",") f)
      (write-line (strcat "  \"active_layer\": \"" (hvac:json-esc (getvar "CLAYER")) "\",") f)
      (write-line (strcat "  \"total_entities\": " (itoa n) ",") f)
      (write-line (strcat "  \"extents\": ["
                          (hvac:num-str (car extmin) 1) "," (hvac:num-str (cadr extmin) 1) ","
                          (hvac:num-str (car extmax) 1) "," (hvac:num-str (cadr extmax) 1) "],") f)
      (write-line (strcat "  \"counts\": {\"LINE\":" (itoa c-line)
                          ",\"POLY\":" (itoa c-poly)
                          ",\"CIRCLE_ARC\":" (itoa c-circ)
                          ",\"TEXT\":" (itoa c-text)
                          ",\"INSERT\":" (itoa c-ins)
                          ",\"DIMENSION\":" (itoa c-dim)
                          ",\"OTHER\":" (itoa c-other) "},") f)
      ;; layers
      (write-line "  \"layers\": [" f)
      (setq first-it T)
      (foreach lay-rec lays
        (write-line (strcat (if first-it "    " "    ,")
                            "{\"name\":\"" (hvac:json-esc (car lay-rec))
                            "\",\"color\":" (itoa (cdr lay-rec)) "}") f)
        (setq first-it nil)
      )
      (write-line "  ]," f)
      ;; blocks
      (write-line "  \"blocks\": [" f)
      (setq first-it T)
      (foreach bc blocks
        (write-line (strcat (if first-it "    " "    ,")
                            "{\"name\":\"" (hvac:json-esc (car bc))
                            "\",\"count\":" (itoa (cdr bc)) "}") f)
        (setq first-it nil)
      )
      (write-line "  ]," f)
      ;; texts
      (write-line "  \"texts\": [" f)
      (setq first-it T)
      (foreach lay-rec texts
        (write-line (strcat (if first-it "    " "    ,")
                            "{\"handle\":\"" (hvac:json-esc (nth 0 lay-rec))
                            "\",\"layer\":\"" (hvac:json-esc (nth 1 lay-rec))
                            "\",\"x\":" (hvac:num-str (nth 2 lay-rec) 1)
                            ",\"y\":" (hvac:num-str (nth 3 lay-rec) 1)
                            ",\"text\":\"" (hvac:json-esc (nth 4 lay-rec)) "\"}") f)
        (setq first-it nil)
      )
      (write-line "  ]," f)
      ;; closed_rooms
      (write-line "  \"closed_regions\": [" f)
      (setq first-it T)
      (foreach lay-rec rooms
        (setq bb (nth 3 lay-rec))
        (write-line (strcat (if first-it "    " "    ,")
                            "{\"handle\":\"" (hvac:json-esc (nth 0 lay-rec))
                            "\",\"layer\":\"" (hvac:json-esc (nth 1 lay-rec))
                            "\",\"area_m2\":" (hvac:num-str (nth 2 lay-rec) 2)
                            ",\"bbox\":[" (hvac:num-str (caar bb) 1) "," (hvac:num-str (cadar bb) 1) ","
                            (hvac:num-str (caadr bb) 1) "," (hvac:num-str (cadadr bb) 1) "]}") f)
        (setq first-it nil)
      )
      (write-line "  ]" f)
      (write-line "}" f)
      (close f)
      ;; 写入完成标记文件
      (setq f (open out-done "w"))
      (if f (progn (write-line "OK" f) (close f)))
      (princ (strcat "\n[DeepSeek 读图] 已扫描图纸 " dwgname
                     " (图元=" (itoa n) " | 图层=" (itoa (length lays))
                     " | 文字=" (itoa (length texts)) " | 闭合区=" (itoa (length rooms))
                     ") -> 已反馈给 DeepSeek API。"))
    )
    (princ "\n[DeepSeek 读图] 无法写入临时上下文文件。")
  )
  (princ)
)

;; ----------------------------------------------------------------------------
;; 4. 命令 HVAIRUN: 执行 DeepSeek 生成的 AutoLISP 绘图脚本并回传结果 JSON
;; ----------------------------------------------------------------------------

(defun c:HVAIRUN (/ tmp exec-lsp res-json res-done f ok first-it item extmin extmax)
  (hvac:begin-cmd)
  (setq tmp (hvac:ai-temp-dir)
        exec-lsp (strcat tmp "geeklab_ai_exec.lsp")
        res-json (strcat tmp "geeklab_cad_result.json")
        res-done (strcat tmp "geeklab_cad_result.done")
        *hvac-ai-created* 0
        *hvac-ai-handles* nil
        *hvac-ai-log* nil
        *hvac-ai-err* ""
        ok nil)
  (if (findfile exec-lsp)
    (progn
      (load exec-lsp "LOAD_FAILED")
      (setq ok (= *hvac-ai-err* ""))
    )
    (setq *hvac-ai-err* "EXEC_SCRIPT_NOT_FOUND")
  )
  (setq extmin (getvar "EXTMIN")
        extmax (getvar "EXTMAX"))
  (if (null extmin) (setq extmin '(0.0 0.0 0.0)))
  (if (null extmax) (setq extmax '(0.0 0.0 0.0)))

  (setq f (open res-json "w"))
  (if f
    (progn
      (write-line "{" f)
      (write-line (strcat "  \"ok\": " (if ok "true" "false") ",") f)
      (write-line (strcat "  \"created_count\": " (itoa *hvac-ai-created*) ",") f)
      (write-line (strcat "  \"drawing\": \"" (hvac:json-esc (getvar "DWGNAME")) "\",") f)
      (write-line (strcat "  \"error\": \"" (hvac:json-esc *hvac-ai-err*) "\",") f)
      (write-line (strcat "  \"extents\": ["
                          (hvac:num-str (car extmin) 1) "," (hvac:num-str (cadr extmin) 1) ","
                          (hvac:num-str (car extmax) 1) "," (hvac:num-str (cadr extmax) 1) "],") f)
      (write-line "  \"handles\": [" f)
      (setq first-it T)
      (foreach item *hvac-ai-handles*
        (write-line (strcat (if first-it "    " "    ,") "\"" (hvac:json-esc item) "\"") f)
        (setq first-it nil)
      )
      (write-line "  ]," f)
      (write-line "  \"log\": [" f)
      (setq first-it T)
      (foreach item *hvac-ai-log*
        (write-line (strcat (if first-it "    " "    ,") "\"" (hvac:json-esc item) "\"") f)
        (setq first-it nil)
      )
      (write-line "  ]" f)
      (write-line "}" f)
      (close f)
      (setq f (open res-done "w"))
      (if f (progn (write-line "OK" f) (close f)))
    )
  )
  (princ (strcat "\n[DeepSeek 绘图] 本步已新建 " (itoa *hvac-ai-created*) " 个图元 (单步 UNDO 可撤销)"
                 (if (/= *hvac-ai-err* "") (strcat " | 提示: " *hvac-ai-err*) " | 已回传 DeepSeek API。")))
  (hvac:end-cmd)
)

;; ----------------------------------------------------------------------------
;; 5. 命令 HVAIECHO / DSDRAW / DSREAD / DSCFG: 命令行直接接管入口
;; ----------------------------------------------------------------------------

(defun c:HVAIECHO (/ p f line)
  (setq p (strcat (hvac:ai-temp-dir) "geeklab_ai_reply.txt"))
  (if (and (findfile p) (setq f (open p "r")))
    (progn
      (princ "\n---------------- DeepSeek CAD 智能绘图反馈 ----------------")
      (while (setq line (read-line f))
        (princ (strcat "\n  " line))
      )
      (princ "\n-----------------------------------------------------------")
      (close f)
    )
  )
  (princ)
)

(defun c:DSDRAW (/ prompt-s req-path f)
  ;; 直接在 AutoCAD 命令行接管输入, 无需切换窗口即可驱动 DeepSeek 读图+画图闭环
  (hvac:init-defaults)
  (setq prompt-s (getstring T "\n[DeepSeek CAD 接管绘图] 请输入指令 (例: 读取当前图纸并在机房布置2台冷机与3台水泵) > "))
  (if (and prompt-s (> (strlen (hvac:str-trim prompt-s)) 1))
    (progn
      (if hvac:launch-panel (hvac:launch-panel))
      (setq req-path (strcat (hvac:ai-temp-dir) "geeklab_ai_req.json"))
      (setq f (open req-path "w"))
      (if f
        (progn
          (write-line (strcat "{\"prompt\":\"" (hvac:json-esc (hvac:str-trim prompt-s))
                              "\",\"drawing\":\"" (hvac:json-esc (getvar "DWGNAME")) "\"}") f)
          (close f)
          (princ "\n[DeepSeek] 指令已提交至 DeepSeek 双向代理, 正在自动读图并在 CAD 中绘图...")
        )
        (princ "\n[DeepSeek] 无法写入临时请求文件。")
      )
    )
    (princ "\n[DeepSeek] 已取消。您也可以直接在侧边 Claude 暗色终端中输入指令。")
  )
  (princ)
)

(defun c:DSREAD ()
  (c:HVAISCAN)
  (if hvac:launch-panel (hvac:launch-panel))
  (princ)
)

(defun c:DSCFG ()
  (if (and hvac:launch-hub (hvac:launch-hub))
    (princ "\n[GeekLab v8.0 Claude Code 桌面中心] 已启动宽屏中心（Claude Code MCP 底层 + DeepSeek 暖通专家库 + 712 原厂图库）。")
    (if hvac:launch-panel (hvac:launch-panel))
  )
  (princ "\n[Claude Code 底层 × DeepSeek 暖通专家库极速配置指南 · 作者: 彭工]")
  (princ "\n  1. 宽屏中心点击【Claude Code 引擎】可安装本机 CLI、一键注册 MCP 或配置 Anthropic API")
  (princ "\n  2. 点击【DeepSeek 专家库】可一键跳转 DeepSeek 开放平台登录与充值，供 Claude Code 提问国标与选型")
  (princ "\n  3. 在 CAD 命令行输入 DSDRAW 即可接管命令行读图画图, 输入 DSREAD 刷新图纸上下文。")
  (princ)
)

(princ)
