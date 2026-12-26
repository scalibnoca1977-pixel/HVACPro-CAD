;;; ============================================================================
;;; GeekLab HVAC Community CAD Plugin - Universal Entry Loader (Pure 7-bit ASCII)
;;; Release: v8.0.0 (Claude Code Runtime + DeepSeek Expert KB, Apple HIG Hub, 10 Modules, 227 Commands)
;;; Author: Peng Gong (Kairos) - GeekLab HVAC Open Community
;;; Compatible with: AutoCAD 2004-2027+, AutoCAD LT 2024+, ZWCAD, GstarCAD, BricsCAD
;;; Automatically selects UTF-8 (LISPSYS > 0) or GBK/CP936 (ANSI CAD) modules,
;;; loads native menu/toolbar, user AI plugins, and launches persistent side panel.
;;; ============================================================================

(defun hvac:normalize-dir (path / len ch res i c)
  (if (and path (= (type path) 'STR) (> (strlen path) 0))
    (progn
      (setq res "" i 1 len (strlen path))
      (while (<= i len)
        (setq c (substr path i 1))
        (if (= c "\\") (setq c "/"))
        (setq res (strcat res c))
        (setq i (1+ i))
      )
      (setq len (strlen res))
      (setq ch (substr res len 1))
      (if (= ch "/") res (strcat res "/"))
    )
    ""
  )
)

(defun hvac:dir-of-file (filepath / norm i last-slash)
  (setq norm (hvac:normalize-dir filepath))
  (if (and (> (strlen norm) 0) (= (substr norm (strlen norm) 1) "/"))
    (setq norm (substr norm 1 (1- (strlen norm))))
  )
  (setq i 1 last-slash 0)
  (while (<= i (strlen norm))
    (if (= (substr norm i 1) "/") (setq last-slash i))
    (setq i (1+ i))
  )
  (if (> last-slash 0)
    (substr norm 1 last-slash)
    ""
  )
)

(defun hvac:valid-root-p (dir / d)
  (setq d (hvac:normalize-dir dir))
  (and (> (strlen d) 0)
       (or (findfile (strcat d "core/utf8/00_compat.lsp"))
           (findfile (strcat d "core/gbk/00_compat.lsp"))
           (findfile (strcat d "core/00_compat.lsp"))))
)

(defun hvac:candidate-roots (/ appdata progfiles allusers userprof dwgpre cands)
  (setq cands nil)
  (if (and (setq appdata (getenv "APPDATA")) (> (strlen appdata) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac:normalize-dir appdata) "Autodesk/ApplicationPlugins/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir appdata) "HVACPro/HVACPro.bundle/Contents/")
        )
      )
    )
  )
  (if (and (setq progfiles (getenv "PROGRAMFILES")) (> (strlen progfiles) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac:normalize-dir progfiles) "Autodesk/ApplicationPlugins/HVACPro.bundle/Contents/")
        )
      )
    )
  )
  (if (and (setq allusers (getenv "ALLUSERSPROFILE")) (> (strlen allusers) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac:normalize-dir allusers) "Autodesk/ApplicationPlugins/HVACPro.bundle/Contents/")
        )
      )
    )
  )
  (if (and (setq userprof (getenv "USERPROFILE")) (> (strlen userprof) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac:normalize-dir userprof) "Desktop/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "Desktop/HVACPro_CAD_Plugin/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "Desktop/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "Downloads/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "Downloads/HVACPro_CAD_Plugin/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "Downloads/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "OneDrive/Desktop/HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir userprof) "OneDrive/Desktop/HVACPro.bundle/Contents/")
        )
      )
    )
  )
  (if (and (setq dwgpre (getvar "DWGPREFIX")) (> (strlen dwgpre) 0))
    (setq cands
      (append cands
        (list
          (strcat (hvac:normalize-dir dwgpre) "HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir dwgpre) "HVACPro_CAD_Plugin/HVACPro.bundle/Contents/")
          (strcat (hvac:normalize-dir dwgpre) "Contents/")
        )
      )
    )
  )
  cands
)

(defun hvac:detect-root (/ found res cand)
  (setq res nil)
  (cond
    ((and *hvac-root* (= (type *hvac-root*) 'STR) (hvac:valid-root-p *hvac-root*))
     (setq res (hvac:normalize-dir *hvac-root*))
    )
    ((and (setq found (findfile "HVACPro.lsp"))
          (hvac:valid-root-p (hvac:dir-of-file found)))
     (setq res (hvac:dir-of-file found))
    )
    ((and (setq found (findfile "Contents/HVACPro.lsp"))
          (hvac:valid-root-p (hvac:dir-of-file found)))
     (setq res (hvac:dir-of-file found))
    )
    ((and (setq found (findfile "HVACPro.bundle/Contents/HVACPro.lsp"))
          (hvac:valid-root-p (hvac:dir-of-file found)))
     (setq res (hvac:dir-of-file found))
    )
    (T
     (foreach cand (hvac:candidate-roots)
       (if (and (null res) (hvac:valid-root-p cand))
         (setq res (hvac:normalize-dir cand))
       )
     )
    )
  )
  (if res res "")
)

(defun hvac:detect-encoding (/ lispsys)
  ;; AutoCAD 2021+ / AutoCAD LT 2024+ / ZWCAD 2025+ with Unicode LISP engine set LISPSYS=1 or 2.
  ;; AutoCAD 2004-2020, AutoCAD with LISPSYS=0, ZWCAD <=2024, GstarCAD ANSI use GBK (CP936).
  (if (and *hvac-force-encoding*
           (member *hvac-force-encoding* '("utf8" "gbk")))
    *hvac-force-encoding*
    (progn
      (setq lispsys (getvar "LISPSYS"))
      (if (and (numberp lispsys) (> lispsys 0))
        "utf8"
        "gbk"
      )
    )
  )
)

(defun hvac:resolve-module (root enc fname / p1 p2 p3)
  (setq p1 (strcat root "core/" enc "/" fname))
  (setq p2 (strcat root "core/" fname))
  (setq p3 (strcat root fname))
  (cond
    ((findfile p1) p1)
    ((findfile p2) p2)
    ((findfile p3) p3)
    (T nil)
  )
)

(defun hvac:resolve-dcl-path (/ p1 p2)
  (setq p1 (strcat *hvac-root* "ui/" *hvac-encoding* "/hvacpro.dcl"))
  (setq p2 (strcat *hvac-root* "ui/hvacpro.dcl"))
  (cond
    ((findfile p1) p1)
    ((findfile p2) p2)
    ((findfile "hvacpro.dcl") (findfile "hvacpro.dcl"))
    (T nil)
  )
)

(defun hvac:resolve-menu-path (/ p1 p2)
  (setq p1 (strcat *hvac-root* "menu/" *hvac-encoding* "/HVACPro.mnu"))
  (setq p2 (strcat *hvac-root* "menu/HVACPro.mnu"))
  (cond
    ((findfile p1) p1)
    ((findfile p2) p2)
    (T nil)
  )
)

(defun hvac:resolve-panel-exe (/ arch p64 p86 pbat)
  (setq arch (getenv "PROCESSOR_ARCHITECTURE"))
  (setq p64 (strcat *hvac-root* "panel/HVACDockPanel_x64.exe"))
  (setq p86 (strcat *hvac-root* "panel/HVACDockPanel_x86.exe"))
  (setq pbat (strcat *hvac-root* "panel/launch_panel.bat"))
  (cond
    ((and arch (= (strcase arch) "X86") (findfile p86)) (findfile p86))
    ((findfile p64) (findfile p64))
    ((findfile p86) (findfile p86))
    ((findfile pbat) (findfile pbat))
    (T nil)
  )
)

(defun hvac:launch-panel (/ exe)
  (setq exe (hvac:resolve-panel-exe))
  (if exe
    (progn
      (startapp exe)
      T
    )
    nil
  )
)

(defun hvac:resolve-hub-exe (/ arch h64 h86 hbat)
  (setq arch (getenv "PROCESSOR_ARCHITECTURE"))
  (setq h64 (strcat *hvac-root* "hub/GeekLab_HVAC_Hub_x64.exe"))
  (setq h86 (strcat *hvac-root* "hub/GeekLab_HVAC_Hub_x86.exe"))
  (setq hbat (strcat *hvac-root* "hub/launch_hub.bat"))
  (cond
    ((and arch (= (strcase arch) "X86") (findfile h86)) (findfile h86))
    ((findfile h64) (findfile h64))
    ((findfile h86) (findfile h86))
    ((findfile hbat) (findfile hbat))
    (T nil)
  )
)

(defun hvac:launch-hub (/ exe)
  (setq exe (hvac:resolve-hub-exe))
  (if exe
    (progn
      (startapp exe)
      T
    )
    nil
  )
)

(defun hvac:try-load-menu (/ mnu old-fd old-cmd cmd-act)
  ;; Never invoke synchronous (command "_.MENULOAD") while CAD is busy in startup/another command
  (setq cmd-act (getvar "CMDACTIVE"))
  (if (and (null (menugroup "HVACPRO"))
           (or (null cmd-act) (= cmd-act 0)))
    (if (setq mnu (hvac:resolve-menu-path))
      (progn
        (setq old-cmd (getvar "CMDECHO"))
        (setq old-fd  (getvar "FILEDIA"))
        (setvar "CMDECHO" 0)
        (if old-fd (setvar "FILEDIA" 0))
        (if (and command-s (= (type command-s) 'SUBR))
          (command-s "_.MENULOAD" mnu)
          (command "_.MENULOAD" mnu)
        )
        (if old-fd (setvar "FILEDIA" old-fd))
        (if old-cmd (setvar "CMDECHO" old-cmd))
      )
    )
  )
  (if (and (getvar "MENUBAR") (= (getvar "MENUBAR") 0))
    (setvar "MENUBAR" 1)
  )
  (princ)
)

(defun hvac:bootstrap (/ root enc modules mod path ok-cnt fail-cnt)
  (setq root (hvac:detect-root))
  (setq *hvac-root* root)
  (setq enc (hvac:detect-encoding))
  (setq *hvac-encoding* enc)
  (setq *hvac-version* "8.0.0")
  (setq modules
    (list
      "00_compat.lsp"
      "01_standards.lsp"
      "02_settings.lsp"
      "03_duct.lsp"
      "04_terminal.lsp"
      "05_pipe.lsp"
      "06_calc_hvac.lsp"
      "07_smoke.lsp"
      "08_annotate.lsp"
      "09_schematic.lsp"
      "10_takeoff.lsp"
      "11_audit.lsp"
      "12_utils.lsp"
      "13_psychro_cad.lsp"
      "14_cleanroom_seismic.lsp"
      "15_hydronic_heating.lsp"
      "16_details_blocks.lsp"
      "17_cad_pro_tools.lsp"
      "18_underlay_diff.lsp"
      "19_cad_efficiency.lsp"
      "20_rooms_excel_blocks.lsp"
      "21_audit_plot_calc_ai.lsp"
      "22_engineering_cad_pro.lsp"
      "23_hvac_design_pro.lsp"
      "24_deepseek_cad_agent.lsp"
    )
  )
  (setq ok-cnt 0 fail-cnt 0)
  (foreach mod modules
    (setq path (hvac:resolve-module root enc mod))
    (if path
      (progn
        (load path)
        (setq ok-cnt (1+ ok-cnt))
      )
      (progn
        (princ (strcat "\n[GeekLab] Warning: Missing module " mod))
        (setq fail-cnt (1+ fail-cnt))
      )
    )
  )
  (if (and (= fail-cnt 0) hvac:init-defaults)
    (hvac:init-defaults)
  )
  ;; Auto-load native CAD menu safely only when command processor is idle
  (if (and (= fail-cnt 0) (null *hvac-menu-checked*))
    (progn
      (setq *hvac-menu-checked* T)
      (hvac:try-load-menu)
    )
  )
  ;; Auto-launch persistent dockable/floating side panel on CAD startup (single-instance mutex)
  (if (and (= fail-cnt 0) *hvac-auto-panel* (null *hvac-panel-booted*))
    (progn
      (setq *hvac-panel-booted* T)
      (hvac:launch-panel)
    )
  )
  (if (and (= fail-cnt 0) hvac:print-banner)
    (hvac:print-banner ok-cnt enc)
    (princ (strcat "\n[GeekLab] Loaded " (itoa ok-cnt) " modules (" enc "). Type HVPANEL, HVAI, or HV."))
  )
  (princ)
)

(defun c:HVRELOAD ()
  (setq *hvac-panel-booted* nil)
  (hvac:bootstrap)
  (princ)
)

(defun c:HVMENU ()
  (hvac:try-load-menu)
  (princ "\n[GeekLab] Menu and docked toolbar check completed.")
  (princ)
)

(defun c:HVPANEL ()
  (if (hvac:launch-panel)
    (princ "\n[GeekLab] Dockable side panel launched/activated.")
    (progn
      (princ "\n[GeekLab] Side panel binary not found; opening built-in DCL toolbox (HV)...")
      (if c:HV (c:HV))
    )
  )
  (princ)
)

;; Auto-bootstrap on load
(hvac:bootstrap)
(princ)
