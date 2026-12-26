// ============================================================================
// GeekLab 暖通社 CAD智能设计辅助插件 - hvacpro.dcl
// 原生 CAD 对话框界面定义 (简洁工程风，兼容 AutoCAD 2004-2027+ / 中望 / 浩辰)
// ============================================================================

// 1. 主功能导航面板 (HV / HVAC)
hvac_main : dialog {
  label = "GeekLab 暖通社 CAD智能设计辅助插件 v8.0 · 作者: 彭工 (Claude Code 底层 · 227项命令)";
  : row {
    : boxed_column {
      label = "十大功能模块";
      : list_box {
        key = "lst_cat";
        width = 26;
        height = 16;
      }
    }
    : boxed_column {
      label = "命令列表 (双击或点执行)";
      : list_box {
        key = "lst_cmd";
        width = 48;
        height = 14;
      }
    }
  }
  : text {
    key = "txt_info";
    label = "";
  }
  : row {
    : button { key = "btn_run";   label = "执行选中命令"; is_default = true; width = 15; }
    : button { key = "btn_panel"; label = "打开侧边拖窗"; width = 15; }
    : button { key = "btn_set";   label = "比例设置(HVSET)"; width = 16; }
    : button { key = "btn_lay";   label = "国标图层(HVLAY)"; width = 16; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 2. 全局比例与参数设置 (HVSET)
hvac_settings : dialog {
  label = "GeekLab 暖通社 - 绘图比例与默认参数设置";
  : boxed_column {
    label = "出图比例、文字与侧边拖窗";
    : popup_list { key = "ed_scale_pop"; label = "常用比例 1:"; edit_width = 14; }
    : edit_box   { key = "ed_scale";     label = "自定义比例分母:"; edit_width = 12; }
    : edit_box   { key = "ed_texth";     label = "图纸打印字高(mm):"; edit_width = 12; }
    : toggle     { key = "chk_autopanel"; label = "打开 CAD 时自动弹出常驻侧边拖窗面板"; }
  }
  : boxed_column {
    label = "风管与水管默认参数";
    : row {
      : edit_box { key = "ed_duct_w";  label = "默认风管宽W(mm):"; edit_width = 10; }
      : edit_box { key = "ed_duct_h";  label = "默认风管高H(mm):"; edit_width = 10; }
    }
    : row {
      : edit_box { key = "ed_duct_el"; label = "默认中心标高(m):"; edit_width = 10; }
      : edit_box { key = "ed_pipe_dn"; label = "默认水管DN(mm):";  edit_width = 10; }
    }
    : edit_box { key = "ed_pipe_gap"; label = "多管并行绘制间距(mm):"; edit_width = 10; }
  }
  ok_cancel;
}

// 3. 风管绘制参数面板 (FD)
hvac_duct_draw : dialog {
  label = "绘制双线风管 (FD)";
  : boxed_column {
    label = "系统、截面与贴墙对齐";
    : popup_list { key = "pop_sys"; label = "风管系统:"; edit_width = 24; }
    : radio_row {
      label = "风管断面形状";
      : radio_button { key = "rad_rect";  label = "矩形风管 (W x H)"; }
      : radio_button { key = "rad_round"; label = "圆形风管 (直径 D)"; }
    }
    : radio_row {
      label = "定位基准对齐 (支持贴墙/贴梁)";
      : radio_button { key = "rad_ac"; label = "居中(C)"; }
      : radio_button { key = "rad_al"; label = "左平(L)"; }
      : radio_button { key = "rad_ar"; label = "右平(R)"; }
    }
    : row {
      : edit_box { key = "ed_w"; label = "宽度W / 直径D(mm):"; edit_width = 10; }
      : edit_box { key = "ed_h"; label = "高度H(mm):";         edit_width = 10; }
    }
    : row {
      : edit_box { key = "ed_el";  label = "中心标高(m):"; edit_width = 10; }
      : edit_box { key = "ed_q";   label = "风量(m3/h):";  edit_width = 10; }
    }
    : edit_box { key = "ed_ins"; label = "保温厚度(mm, 0=不保温):"; edit_width = 10; }
  }
  : row {
    : toggle { key = "chk_cen"; label = "绘制风管中心线"; }
    : toggle { key = "chk_lbl"; label = "自动标注规格与标高"; }
  }
  ok_cancel;
}

// 4. 风口布置面板 (FK)
hvac_diffuser : dialog {
  label = "布置国标风口 (FK)";
  : boxed_column {
    label = "风口参数";
    : popup_list { key = "pop_dtype"; label = "风口类型:"; edit_width = 24; }
    : row {
      : edit_box { key = "ed_dw"; label = "宽度W/直径(mm):"; edit_width = 10; }
      : edit_box { key = "ed_dh"; label = "高度H(mm):";      edit_width = 10; }
    }
    : edit_box { key = "ed_dq"; label = "单口风量(m3/h):"; edit_width = 10; }
    : toggle   { key = "chk_dlbl"; label = "布置时自动标注规格风量"; }
  }
  ok_cancel;
}

// 5. 水管绘制面板 (SG)
hvac_pipe_draw : dialog {
  label = "绘制空调/采暖水管 (SG)";
  : boxed_column {
    label = "管道参数";
    : popup_list { key = "pop_psys"; label = "管路组合:"; edit_width = 28; }
    : row {
      : edit_box { key = "ed_pdn"; label = "公称管径 DN:"; edit_width = 10; }
      : edit_box { key = "ed_pel"; label = "管中心标高(m):"; edit_width = 10; }
    }
    : edit_box { key = "ed_pgap"; label = "并行管间距(mm):"; edit_width = 10; }
  }
  ok_cancel;
}

// 6. 风管水力计算器 (FLJS)
hvac_calc_duct : dialog {
  label = "风管水力计算与国标选型 (FLJS - GB 50243-2016)";
  : boxed_column {
    label = "输入参数";
    : row {
      : edit_box { key = "fl_q";    label = "风量 Q(m3/h):";   edit_width = 10; }
      : edit_box { key = "fl_vmax"; label = "控制风速(m/s):"; edit_width = 8;  }
    }
    : radio_row {
      : radio_button { key = "fl_rect";  label = "矩形风管"; }
      : radio_button { key = "fl_round"; label = "圆形风管"; }
    }
    : row {
      : edit_box { key = "fl_w"; label = "宽W/径D(mm):"; edit_width = 10; }
      : edit_box { key = "fl_h"; label = "高H(mm):";     edit_width = 10; }
    }
    : row {
      : edit_box { key = "fl_len";  label = "管段长(m):"; edit_width = 10; }
      : edit_box { key = "fl_zeta"; label = "局部阻系数:"; edit_width = 10; }
    }
    : popup_list { key = "fl_pcls"; label = "压力等级:"; edit_width = 24; }
  }
  : boxed_column {
    label = "计算结果";
    : text { key = "fl_out1"; label = ""; width = 56; }
    : text { key = "fl_out2"; label = ""; width = 56; }
    : text { key = "fl_out3"; label = ""; width = 56; }
  }
  : row {
    : button { key = "btn_auto";  label = "自动选截面"; width = 12; }
    : button { key = "btn_check"; label = "校核当前";   width = 11; }
    : button { key = "btn_apply"; label = "应用到FD";   width = 11; }
    : button { key = "btn_table"; label = "生成图面表"; width = 12; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 8; }
  }
}

// 7. 水管水力计算器 (SLJS)
hvac_calc_pipe : dialog {
  label = "空调/采暖水管水力计算器 (SLJS)";
  : boxed_column {
    label = "负荷与管路参数";
    : row {
      : edit_box { key = "sl_kw";   label = "负荷 Q(kW,0按流量):"; edit_width = 10; }
      : edit_box { key = "sl_dt";   label = "温差 dT(℃):";        edit_width = 8;  }
    }
    : row {
      : edit_box { key = "sl_flow"; label = "流量 G(m3/h):"; edit_width = 10; }
      : edit_box { key = "sl_dn";   label = "公称管径 DN:";  edit_width = 8;  }
    }
    : row {
      : radio_row {
        label = "管材";
        : radio_button { key = "sl_steel";   label = "钢管"; }
        : radio_button { key = "sl_plastic"; label = "塑料管"; }
      }
      : radio_row {
        label = "水温";
        : radio_button { key = "sl_cold"; label = "冷水(7-12℃)"; }
        : radio_button { key = "sl_hot";  label = "热水(50℃)"; }
      }
    }
    : row {
      : edit_box { key = "sl_len";  label = "管段长(m):"; edit_width = 10; }
      : edit_box { key = "sl_zeta"; label = "局部阻系数:"; edit_width = 8; }
    }
  }
  : boxed_column {
    label = "水力计算结果";
    : text { key = "sl_out1"; label = ""; width = 58; }
    : text { key = "sl_out2"; label = ""; width = 58; }
  }
  : row {
    : button { key = "btn_auto";  label = "自动选DN";   width = 12; }
    : button { key = "btn_check"; label = "校核当前";   width = 11; }
    : button { key = "btn_apply"; label = "应用到SG";   width = 11; }
    : button { key = "btn_table"; label = "生成图面表"; width = 12; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 8; }
  }
}

// 8. 房间冷热负荷与新风估算器 (FHJS)
hvac_calc_load : dialog {
  label = "房间冷热负荷与通风量估算 (FHJS - GB 50736)";
  : boxed_column {
    label = "房间参数";
    : popup_list { key = "fh_type"; label = "房间用途:"; edit_width = 24; }
    : row {
      : edit_box { key = "fh_area"; label = "房间面积(m2):"; edit_width = 10; }
      : edit_box { key = "fh_h";    label = "房间净高(m):";  edit_width = 10; }
    }
  }
  : boxed_column {
    label = "估算结果";
    : text { key = "fh_out1"; label = ""; width = 58; }
    : text { key = "fh_out2"; label = ""; width = 58; }
  }
  : row {
    : button { key = "btn_calc";  label = "重新计算";   width = 14; }
    : button { key = "btn_stamp"; label = "标注到图面"; width = 14; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 9. 湿空气焓湿图状态计算器 (HXJS)
hvac_calc_psychro : dialog {
  label = "湿空气焓湿图与处理过程计算 (HXJS)";
  : boxed_column {
    label = "状态点输入";
    : row {
      : edit_box { key = "hx_t1";  label = "初态干球t1(℃):"; edit_width = 8; }
      : edit_box { key = "hx_rh1"; label = "初态湿度RH1(%):"; edit_width = 8; }
    }
    : row {
      : edit_box { key = "hx_t2";  label = "终态干球t2(℃):"; edit_width = 8; }
      : edit_box { key = "hx_rh2"; label = "终态湿度RH2(%):"; edit_width = 8; }
    }
    : row {
      : edit_box { key = "hx_p"; label = "大气压(kPa):"; edit_width = 8; }
      : edit_box { key = "hx_q"; label = "处理风量(m3/h):"; edit_width = 10; }
    }
  }
  : boxed_column {
    label = "焓湿参数计算结果";
    : text { key = "hx_out1"; label = ""; width = 62; }
    : text { key = "hx_out2"; label = ""; width = 62; }
    : text { key = "hx_out3"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc";  label = "计算状态点"; width = 14; }
    : button { key = "btn_table"; label = "生成图面表"; width = 14; }
    : button { key = "cancel";    label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 10. 机械排烟计算器 (PYJS - GB 51251-2017)
hvac_calc_smoke : dialog {
  label = "机械排烟系统计算 (PYJS - GB 51251-2017)";
  : boxed_column {
    label = "防烟分区参数";
    : popup_list { key = "py_type"; label = "场所类型:"; edit_width = 24; }
    : row {
      : edit_box { key = "py_area"; label = "防烟分区面积(m2):"; edit_width = 10; }
      : edit_box { key = "py_h";    label = "空间净高 H(m):";    edit_width = 10; }
    }
    : row {
      : edit_box { key = "py_db";   label = "设计烟层厚db(m):"; edit_width = 10; }
      : edit_box { key = "py_ncnt"; label = "排烟口数量(个):";  edit_width = 10; }
    }
    : toggle { key = "py_wall"; label = "排烟口靠墙(<2De)或侧墙布置 (位置系数取 0.5)"; }
  }
  : boxed_column {
    label = "排烟计算与强条校核";
    : text { key = "py_out1"; label = ""; width = 62; }
    : text { key = "py_out2"; label = ""; width = 62; }
    : text { key = "py_out3"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算校核";   width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 11; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 11. 机械加压送风计算器 (JYJS - GB 51251-2017)
hvac_calc_press : dialog {
  label = "机械加压送风计算 (JYJS - GB 51251-2017)";
  : boxed_column {
    label = "防烟部位参数";
    : popup_list { key = "jy_mode"; label = "送风系统形式:"; edit_width = 34; }
    : row {
      : edit_box { key = "jy_h";   label = "负担高度(m):"; edit_width = 10; }
      : edit_box { key = "jy_flr"; label = "服务层数:";    edit_width = 10; }
    }
    : row {
      : edit_box { key = "jy_dw";  label = "疏散门宽(m):"; edit_width = 8; }
      : edit_box { key = "jy_dh";  label = "疏散门高(m):"; edit_width = 8; }
      : edit_box { key = "jy_dpf"; label = "单层门数:";    edit_width = 6; }
    }
  }
  : boxed_column {
    label = "加压送风量计算与查表校核";
    : text { key = "jy_out1"; label = ""; width = 64; }
    : text { key = "jy_out2"; label = ""; width = 64; }
    : text { key = "jy_out3"; label = ""; width = 64; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算校核";   width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 11; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 12. CAD 全矢量焓湿图绘制配置面板 (HXTU)
hvac_psy_chart : dialog {
  label = "绘制 CAD 全矢量焓湿图 (HXTU - ASHRAE Hyland-Wexler)";
  : boxed_column {
    label = "坐标系与海拔设置";
    : radio_row {
      label = "焓湿图坐标系";
      : radio_button { key = "pc_gb";     label = "中国国标 135度斜角 i-d 图"; }
      : radio_button { key = "pc_ashrae"; label = "ASHRAE 正交 t-d 焓湿图"; }
    }
    : row {
      : edit_box { key = "pc_alt";  label = "工程海拔(m, 0~5000):"; edit_width = 10; }
      : edit_box { key = "pc_patm"; label = "对应大气压(kPa):";     edit_width = 10; }
    }
  }
  : boxed_column {
    label = "标准参考区叠加";
    : toggle { key = "pc_comf"; label = "叠加 GB 50736 冬/夏季人体热舒适区"; }
    : toggle { key = "pc_dc";   label = "叠加 ASHRAE TC 9.9 数据中心推荐运行区"; }
  }
  ok_cancel;
}

// 13. 六输入模式 14 项湿空气状态点求解器 (HXPT)
hvac_psy_state : dialog {
  label = "湿空气 14 项状态点高精度计算器 (HXPT)";
  : boxed_column {
    label = "已知参数输入";
    : popup_list { key = "ps_mode"; label = "输入参数组合:"; edit_width = 34; }
    : row {
      : edit_box { key = "ps_v1";  label = "参数1 (t或h):"; edit_width = 10; }
      : edit_box { key = "ps_v2";  label = "参数2 (RH/tw/td/d/h):"; edit_width = 10; }
    }
    : row {
      : edit_box { key = "ps_alt"; label = "海拔高度(m):"; edit_width = 10; }
      : edit_box { key = "ps_lbl"; label = "状态点代号:";  edit_width = 10; }
    }
  }
  : boxed_column {
    label = "全部 14 项热力状态参数 (Hyland-Wexler 真实气体解)";
    : text { key = "ps_out1"; label = ""; width = 66; }
    : text { key = "ps_out2"; label = ""; width = 66; }
    : text { key = "ps_out3"; label = ""; width = 66; }
  }
  : row {
    : button { key = "btn_calc"; label = "求解状态";   width = 12; }
    : button { key = "btn_plot"; label = "落点焓湿图"; width = 13; }
    : button { key = "btn_tbl";  label = "插入参数表"; width = 13; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 14. 夏季一次回风全流程计算器 (HXYC)
hvac_psy_1ret : dialog {
  label = "夏季一次回风空气处理过程 (HXYC: W-C-L-O-N)";
  : boxed_column {
    label = "设计边界条件";
    : row {
      : edit_box { key = "yc_tw";  label = "室外干球tW(℃):"; edit_width = 8; }
      : edit_box { key = "yc_rhw"; label = "室外湿度(%):";    edit_width = 8; }
      : edit_box { key = "yc_alt"; label = "海拔(m):";        edit_width = 8; }
    }
    : row {
      : edit_box { key = "yc_tn";  label = "室内干球tN(℃):"; edit_width = 8; }
      : edit_box { key = "yc_rhn"; label = "室内湿度(%):";    edit_width = 8; }
      : edit_box { key = "yc_far"; label = "新风比(%):";      edit_width = 8; }
    }
    : row {
      : edit_box { key = "yc_q";  label = "总送风量(m3/h):"; edit_width = 10; }
      : edit_box { key = "yc_dt"; label = "送风温差(℃):";    edit_width = 8; }
    }
  }
  : boxed_column {
    label = "空调机组(AHU)冷量/析湿/再热计算结果";
    : text { key = "yc_out1"; label = ""; width = 68; }
    : text { key = "yc_out2"; label = ""; width = 68; }
    : text { key = "yc_out3"; label = ""; width = 68; }
  }
  : row {
    : button { key = "btn_calc"; label = "重新计算";   width = 11; }
    : button { key = "btn_plot"; label = "绘入焓湿图"; width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 10; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 8; }
  }
}

// 15. 机电抗震支吊架计算器 (KZJS - GB 50981-2014)
hvac_calc_seismic : dialog {
  label = "机电抗震支吊架水平力计算与统计 (KZJS - GB 50981)";
  : boxed_column {
    label = "抗震设防参数";
    : popup_list { key = "kz_deg"; label = "抗震设防烈度:"; edit_width = 24; }
    : edit_box   { key = "kz_wt";  label = "单架承担管线及介质总重(kg):"; edit_width = 10; }
    : toggle     { key = "kz_smoke"; label = "防排烟/消防系统风管 (功能系数 gamma=1.4)"; }
  }
  : boxed_column {
    label = "水平地震力计算结果";
    : text { key = "kz_out1"; label = ""; width = 62; }
    : text { key = "kz_out2"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算水平力"; width = 14; }
    : button { key = "btn_bom";  label = "统计支架BOM"; width = 15; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 16. 围护结构热工 K 值与结露验算器 (RGK - GB 50176-2016)
hvac_calc_thermal : dialog {
  label = "围护结构传热系数 K 值与防结露验算 (RGK - GB 50176)";
  : boxed_column {
    label = "复合构造各层 (厚度mm / 导热系数 W/(m·K))";
    : row {
      : edit_box { key = "rg_t1"; label = "主体层厚(mm):"; edit_width = 8; }
      : edit_box { key = "rg_l1"; label = "导热系数1:";    edit_width = 8; }
    }
    : row {
      : edit_box { key = "rg_t2"; label = "保温层厚(mm):"; edit_width = 8; }
      : edit_box { key = "rg_l2"; label = "导热系数2:";    edit_width = 8; }
    }
    : row {
      : edit_box { key = "rg_t3"; label = "抹灰层厚(mm):"; edit_width = 8; }
      : edit_box { key = "rg_l3"; label = "导热系数3:";    edit_width = 8; }
    }
    : row {
      : edit_box { key = "rg_ti"; label = "室内温度(℃):"; edit_width = 7; }
      : edit_box { key = "rg_to"; label = "室外温度(℃):"; edit_width = 7; }
      : edit_box { key = "rg_rh"; label = "室内RH(%):";    edit_width = 7; }
    }
  }
  : boxed_column {
    label = "热工与结露验算结果";
    : text { key = "rg_out1"; label = ""; width = 62; }
    : text { key = "rg_out2"; label = ""; width = 62; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算验算";   width = 14; }
    : button { key = "btn_tbl";  label = "插入热工表"; width = 14; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 17. 多支路水力平衡与平衡阀 Kv 计算器 (SLPH)
hvac_calc_balance : dialog {
  label = "水系统多支路水力平衡与平衡阀选型 (SLPH - GB 50736)";
  : boxed_column {
    label = "并联支路流量(m3/h)与计算阻力(kPa)";
    : row {
      : edit_box { key = "ph_q1";  label = "支路1流量:"; edit_width = 9; }
      : edit_box { key = "ph_dp1"; label = "支路1阻力(kPa):"; edit_width = 9; }
    }
    : row {
      : edit_box { key = "ph_q2";  label = "支路2流量:"; edit_width = 9; }
      : edit_box { key = "ph_dp2"; label = "支路2阻力(kPa):"; edit_width = 9; }
    }
    : row {
      : edit_box { key = "ph_q3";  label = "支路3流量:"; edit_width = 9; }
      : edit_box { key = "ph_dp3"; label = "支路3阻力(kPa):"; edit_width = 9; }
    }
  }
  : boxed_column {
    label = "不平衡率校核与平衡阀 Kv 值";
    : text { key = "ph_out1"; label = ""; width = 64; }
    : text { key = "ph_out2"; label = ""; width = 64; }
  }
  : row {
    : button { key = "btn_calc"; label = "计算平衡";   width = 12; }
    : button { key = "btn_tbl";  label = "插入图面表"; width = 12; }
    : button { key = "btn_csv";  label = "导出CSV";    width = 11; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 9; }
  }
}

// 18. 712 份原厂与国标零错 R2000 DXF 图块、详图与多海拔焓湿图浏览器 (HVBLK)
hvac_block_browser : dialog {
  label = "GeekLab 暖通社 - 共享图库与 712 份原厂及国标零错 R2000 DXF 图块 (HVBLK)";
  : row {
    : popup_list { key = "blk_cat"; label = "图库分类:"; edit_width = 20; }
    : edit_box   { key = "blk_search"; label = "关键词筛选:"; edit_width = 16; }
    : button     { key = "btn_filter"; label = "筛选"; width = 8; }
  }
  : list_box {
    key = "blk_list";
    width = 68;
    height = 14;
  }
  : text { key = "blk_stat"; label = ""; width = 68; }
  : row {
    : edit_box { key = "blk_scale"; label = "插入比例:"; edit_width = 8; }
    : edit_box { key = "blk_rot";   label = "旋转角(度):"; edit_width = 8; }
    : button   { key = "btn_ins";   label = "插入图纸"; is_default = true; width = 14; }
    : button   { key = "cancel";    label = "关闭"; is_cancel = true; width = 10; }
  }
}

// 19. 智能图纸校核问题定位浏览器 (STDW)
hvac_audit_nav : dialog {
  label = "GeekLab 暖通社 - 智能图纸校核问题清单与定位器 (STDW)";
  : text { key = "aud_stat"; label = ""; width = 72; }
  : list_box {
    key = "aud_list";
    width = 72;
    height = 14;
  }
  : row {
    : button { key = "btn_zoom"; label = "立即缩放定位"; is_default = true; width = 18; }
    : button { key = "cancel";   label = "关闭"; is_cancel = true; width = 12; }
  }
}

// 20. GeekLab AI Agent 自然语言智能设计助手 (HVAI)
hvac_ai_agent : dialog {
  label = "GeekLab 暖通社 - AI Agent 自然语言智能设计助手 (HVAI)";
  : boxed_column {
    label = "输入自然语言设计需求 (例: 按左到右重新编号 / 统计办公室面积 / 对比底图 / 图框日期改为今天 / 批量PDF)";
    : edit_box { key = "ai_prompt"; label = "设计指令:"; edit_width = 64; }
  }
  : boxed_column {
    label = "执行方案预览与安全确认 (所有批量修改支持 CAD 一键 UNDO 撤销)";
    : text { key = "ai_plan1"; label = ""; width = 72; }
    : text { key = "ai_plan2"; label = ""; width = 72; }
  }
  : row {
    : button { key = "btn_parse"; label = "解析预览方案"; width = 16; }
    : button { key = "btn_run";   label = "确认并执行"; is_default = true; width = 16; }
    : button { key = "cancel";    label = "取消"; is_cancel = true; width = 10; }
  }
}

