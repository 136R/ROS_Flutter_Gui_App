// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get auto => '自动';

  @override
  String get light => '浅色';

  @override
  String get dark => '暗色';

  @override
  String get connect_robot => '连接机器人';

  @override
  String get connect_robot_subtitle => '请输入机器人IP与端口';

  @override
  String get ip_address => 'IP地址';

  @override
  String get port => '端口';

  @override
  String get http_server_port => 'HTTP 服务端口';

  @override
  String get robot_type => '机器人类型';

  @override
  String get default_config_template => '默认配置模版';

  @override
  String get max_speed => '最大前进速度';

  @override
  String get max_y_speed => '最大横向速度';

  @override
  String get max_angular_speed => '最大角速度';

  @override
  String get map_frame => '地图坐标系';

  @override
  String get odom_frame => '里程计坐标系';

  @override
  String get base_frame => '机器人坐标系';

  @override
  String get laser_frame => '激光雷达坐标系';

  @override
  String get map_topic => '地图话题';

  @override
  String get laser_topic => '激光雷达话题';

  @override
  String get global_path_topic => '全局路径话题';

  @override
  String get local_path_topic => '局部路径话题';

  @override
  String get trace_path_topic => '轨迹路径话题';

  @override
  String get reloc_topic => '重定位话题';

  @override
  String get nav_goal_topic => '导航目标话题';

  @override
  String get odometry_topic => '里程计话题';

  @override
  String get speed_ctrl_topic => '速度控制话题';

  @override
  String get battery_topic => '电池状态话题';

  @override
  String get save => '保存';

  @override
  String get cancel => '取消';

  @override
  String get image_topic => '图像话题';

  @override
  String get screen_orientation => '屏幕方向';

  @override
  String get connect_error => '连接ROS失败，请检查IP和端口是否正确';

  @override
  String get edit => '编辑';

  @override
  String get config_saved => '设置已保存，重启应用后生效';

  @override
  String get ok => '确定';

  @override
  String get image_port => '图像端口';

  @override
  String get image_width => '图像宽度';

  @override
  String get image_height => '图像高度';

  @override
  String get confirm_change => '确认切换';

  @override
  String get switch_template_will_reset_all_settings => '切换模板将重置所有设置';

  @override
  String get portrait => '竖屏';

  @override
  String get landscape => '横屏';

  @override
  String get language => '语言';

  @override
  String get switch_language => '切换语言';

  @override
  String get zh => '中文';

  @override
  String get en => '英文';

  @override
  String get setting => '设置';

  @override
  String get basic_setting => '基础设置';

  @override
  String get topic_setting => '话题设置';

  @override
  String get app_setting => 'APP设置';

  @override
  String get robot_footprint_topic => '机器人尺寸话题';

  @override
  String get local_cost_map_topic => '局部代价地图话题';

  @override
  String get pointcloud2_topic => '点云话题';

  @override
  String get global_costmap_topic => '全局代价地图话题';

  @override
  String get backend_setting => '后端设置';

  @override
  String get map_publish_topic => '地图发布话题';

  @override
  String get map_subscribe_topic => '地图订阅话题';

  @override
  String get map_manager_frame => '地图管理坐标系';

  @override
  String get nav_to_pose_status_topic => '单点导航状态话题';

  @override
  String get nav_through_poses_status_topic => '多点导航状态话题';

  @override
  String get topology_live_topic => '拓扑实时话题';

  @override
  String get topology_json_topic => '拓扑JSON话题';

  @override
  String get topology_publish_topic => '拓扑发布话题';

  @override
  String get diagnostic_topic_label => '诊断话题';

  @override
  String get robot_size => '机器人图标尺寸';

  @override
  String get not_allow_send_nav_goal => '当前模式不允许下发导航模式，请切换至普通模式!';

  @override
  String get gamepad_mapping => '手柄按键映射';

  @override
  String get remap => '重新映射';

  @override
  String get start_mapping_message => '请推动摇杆或按键至该位置，开始映射';

  @override
  String get mapping_reset => '映射已恢复默认设置';

  @override
  String get left_stick_x => '左摇杆 X';

  @override
  String get left_stick_y => '左摇杆 Y';

  @override
  String get right_stick_x => '右摇杆 X';

  @override
  String get right_stick_y => '右摇杆 Y';

  @override
  String get button_a => '按钮 A';

  @override
  String get button_b => '按钮 B';

  @override
  String get button_x => '按钮 X';

  @override
  String get button_y => '按钮 Y';

  @override
  String get camera_fixed_no_layer => '相机视角固定时不可调整图层！';

  @override
  String get switch_to_normal_mode => '请先切换到正常模式,再点击导航点';

  @override
  String get emergency_stop_triggered => '已触发急停！';

  @override
  String get stop_nav => '停止导航';

  @override
  String get stop => '停止';

  @override
  String get layer_grid => '网格图层';

  @override
  String get layer_global_costmap => '全局代价地图';

  @override
  String get layer_local_costmap => '局部代价地图';

  @override
  String get local_costmap_map_style => '显示样式';

  @override
  String get local_costmap_style_raw => '栅格';

  @override
  String get local_costmap_style_costmap => '代价';

  @override
  String get local_costmap_style_obs => '障碍';

  @override
  String get layer_laser => '激光雷达数据';

  @override
  String get layer_pointcloud => '点云数据';

  @override
  String get layer_global_path => '全局路径';

  @override
  String get layer_local_path => '局部路径';

  @override
  String get layer_topology => '拓扑地图';

  @override
  String get map_edit => '地图编辑';

  @override
  String get zoom_in => '放大';

  @override
  String get zoom_out => '缩小';

  @override
  String get center_on_robot => '定位到机器人';

  @override
  String get exit => '退出';

  @override
  String get layers => '图层';

  @override
  String get layer_color => '显示颜色';

  @override
  String get layer_dot_size => '点大小';

  @override
  String get reloc => '重定位';

  @override
  String get reloc_step1_title => '点一下机器人';

  @override
  String get reloc_step1_sub => '现在真正所在的位置';

  @override
  String get reloc_step2_title => '转动转盘';

  @override
  String get reloc_step2_sub => '让车头朝向对上';

  @override
  String get reloc_step3_title => '红点贴住墙后';

  @override
  String get reloc_step3_sub => '点「确认位置」';

  @override
  String get reloc_hint1 => '第 1 步：拖动、缩放地图找到机器人，点一下它真正所在的位置';

  @override
  String get reloc_hint2 => '第 2 步：转动右边转盘，让红色雷达点和墙重合';

  @override
  String get reloc_hint3 => '第 3 步：红点贴住墙了，点「确认位置」';

  @override
  String get reloc_confirm => '确认位置';

  @override
  String get reloc_sent => '已发送，等几秒看雷达点是否对上墙';

  @override
  String get reloc_replace => '重选';

  @override
  String get tap_to_restore_fullscreen => '点一下屏幕恢复全屏';

  @override
  String get manual_landscape_hint => '无法自动切换横屏，请关闭竖屏锁定，并将手机横放。';

  @override
  String get camera => '相机';

  @override
  String get manual_control => '手动控制';

  @override
  String get emergency_stop => '急停';

  @override
  String get stop_navigation => '停止导航';

  @override
  String get open_file => '打开文件';

  @override
  String get save_file => '保存文件';

  @override
  String get undo => '撤销';

  @override
  String get redo => '重做';

  @override
  String get exit_edit_mode => '退出编辑模式';

  @override
  String get add_nav_point => '添加导航点';

  @override
  String get draw_obstacle => '绘制障碍物';

  @override
  String get erase_obstacle => '擦除障碍物';

  @override
  String get add_current_position => '添加当前位置';

  @override
  String get map_management => '地图管理';

  @override
  String get save_success => '保存成功';

  @override
  String get save_success_desc => '已发布拓扑地图与栅格地图';

  @override
  String get save_failed => '保存失败';

  @override
  String get save_as => '另存为';

  @override
  String get map_name => '地图名称';

  @override
  String get save_as_success => '另存为成功';

  @override
  String save_as_desc(Object name) {
    return '已保存为: $name';
  }

  @override
  String get save_as_failed => '另存为失败';

  @override
  String get tool_move => '移动';

  @override
  String get tool_point => '点位';

  @override
  String get tool_route => '拓扑线';

  @override
  String get tool_brush => '画笔';

  @override
  String get tool_eraser => '橡皮';

  @override
  String route_start_selected(Object name) {
    return '已选择起点: $name';
  }

  @override
  String route_created(Object from, Object to) {
    return '已创建连线: $from -> $to';
  }

  @override
  String get route_properties => '拓扑线属性';

  @override
  String direction(Object from, Object to) {
    return '方向: $from -> $to';
  }

  @override
  String get controller => '控制器';

  @override
  String get controller_readonly => '控制器（只读）';

  @override
  String get close => '关闭';

  @override
  String get delete_route => '删除该方向';

  @override
  String get point_properties => '点位属性';

  @override
  String get name => '名称';

  @override
  String get delete_point => '删除该点位';

  @override
  String get retry => '重试';

  @override
  String get no_map => '暂无地图';

  @override
  String get default_dynamic_map_tag => '默认';

  @override
  String get editing_map_tag => '编辑中';

  @override
  String get current_in_use => '当前使用';

  @override
  String get switch_map => '切换';

  @override
  String get delete_map_tooltip_current => '当前使用中，不可删除';

  @override
  String get delete => '删除';

  @override
  String get confirm_delete => '确认删除';

  @override
  String confirm_delete_map(Object name) {
    return '确定要删除地图「$name」吗？此操作不可恢复。';
  }

  @override
  String map_deleted(Object name) {
    return '已删除: $name';
  }

  @override
  String delete_failed(Object e) {
    return '删除失败: $e';
  }

  @override
  String get position_label => '位置';

  @override
  String position_format(Object x, Object y) {
    return '位置: ($x, $y)';
  }

  @override
  String init_error(Object error) {
    return '发生错误：$error';
  }

  @override
  String get diagnostic_warning => '警告';

  @override
  String get diagnostic_error => '错误';

  @override
  String get diagnostic_stale => '失活';

  @override
  String get diagnostic_normal => '正常';

  @override
  String diagnostic_health(Object level, Object component) {
    return '健康诊断:[$level] $component';
  }

  @override
  String diagnostic_hardware(Object id, Object msg) {
    return '硬件ID: $id\n消息: $msg';
  }

  @override
  String error_count(Object count) {
    return '错误: $count';
  }

  @override
  String warn_count(Object count) {
    return '警告: $count';
  }

  @override
  String get nav_point_info => '导航点信息';

  @override
  String get position_coords => '位置坐标';

  @override
  String get coord_x => 'X坐标';

  @override
  String get coord_y => 'Y坐标';

  @override
  String get heading => '方向';

  @override
  String get stop_manual_first => '请先停止手动控制';

  @override
  String nav_goal_sent(Object name) {
    return '已发送导航目标到 $name';
  }

  @override
  String get send_nav_goal => '发送导航目标';

  @override
  String get emergency_stopped => '急停已触发';

  @override
  String get nav_stopped => '导航已停止';

  @override
  String get stop_robot => '停车';

  @override
  String get robot_stopped => '已停车';

  @override
  String get task_layer_no_response => '任务层没响应，请稍后再按一次';

  @override
  String get legend_free => '自由';

  @override
  String get legend_occupied => '障碍';

  @override
  String get legend_unknown => '未知';

  @override
  String get map_tile_colors => '地图颜色';

  @override
  String get map_tile_free_thresh => '自由阈值';

  @override
  String get map_tile_occ_thresh => '障碍阈值';

  @override
  String get nav_goal => '导航目标';

  @override
  String get charge_station => '充电站';

  @override
  String get layer_trace => '轨迹路径';

  @override
  String get layer_robot_footprint => '机器人轮廓';

  @override
  String get camera_image => '相机图像';

  @override
  String get no_map_available => '当前无地图可用，请先选择或创建地图';

  @override
  String get invalid_json => '导入失败：无效的JSON格式';

  @override
  String get data_stale => '超过5s未更新数据';

  @override
  String get unknown_hardware => '未知硬件';

  @override
  String get status => '状态';

  @override
  String get update_time => '更新时间';

  @override
  String get no_detail => '暂无详细信息';

  @override
  String get last_update => '最后更新';

  @override
  String get no_diagnostic_data => '暂无诊断数据';

  @override
  String get no_matching_diagnostic => '没有找到匹配的诊断数据';

  @override
  String get all => '全部';

  @override
  String get clear_filter => '清除筛选';

  @override
  String show_hardware_count(Object count) {
    return '显示 $count 个硬件组';
  }

  @override
  String get clear_all_filter => '清除所有筛选';

  @override
  String component_count(Object count) {
    return '组件数: $count';
  }

  @override
  String get system_diagnostic => '系统诊断';

  @override
  String get refresh => '刷新';

  @override
  String get search_component_hint => '搜索组件名称...';

  @override
  String get status_filter => '状态筛选';

  @override
  String get table_key => '键';

  @override
  String get table_value => '值';

  @override
  String get detail_info => '详细信息';

  @override
  String get diagnostic_overview => '诊断状态总览';

  @override
  String get hardware_id => '硬件ID';

  @override
  String get ssh_config_title => 'SSH 配置';

  @override
  String ssh_target_same_as_robot(String host) {
    return '目标主机与当前机器人 IP 一致：$host';
  }

  @override
  String get ssh_username => '用户名';

  @override
  String get ssh_password => '密码';

  @override
  String get ssh_save_to_backend => '保存到后台';

  @override
  String get ssh_config_saved => 'SSH 配置已保存';

  @override
  String get ssh_remote_section => 'SSH 远程';

  @override
  String get ssh_config_list_tile_title => '登录与端口';

  @override
  String get ssh_not_configured_hint => '未配置（保存在后台 gui_app_settings.json）';

  @override
  String ssh_user_at_host_port(String user, String host, int port) {
    return '$user@$host:$port';
  }

  @override
  String get ssh_required_title => '需要 SSH 配置';

  @override
  String get ssh_required_body => '请配置 SSH 端口、用户名与密码（目标主机与当前机器人 IP 一致，保存到后台）。';

  @override
  String get ssh_go_configure => '去配置';

  @override
  String get ssh_quick_commands_tooltip => 'SSH 快捷指令';

  @override
  String get ssh_terminal_tooltip => 'SSH 终端';

  @override
  String get ssh_quick_page_title => 'SSH 快捷指令';

  @override
  String get ssh_quick_save_list_tooltip => '保存列表';

  @override
  String get ssh_quick_platform_unsupported => '当前平台不支持 SSH';

  @override
  String get ssh_quick_add_title => '添加快捷指令';

  @override
  String get ssh_quick_label_name => '名称';

  @override
  String get ssh_quick_label_cmd => '命令';

  @override
  String get ssh_quick_use_sudo => 'sudo 执行（通过 SSH 密码）';

  @override
  String get ssh_quick_sudo_need_password => '已开启 sudo 时需填写 SSH 密码';

  @override
  String get ssh_quick_no_output => '(无输出)';

  @override
  String get ssh_quick_close => '关闭';

  @override
  String get ssh_quick_cancel => '取消';

  @override
  String get ssh_quick_add_btn => '添加';

  @override
  String get mapping_new_map => '新建地图';

  @override
  String get mapping_confirm_title => '开始建新地图？';

  @override
  String get mapping_confirm_body1 => '导航和任务层会停掉，正在做的任务会被取消';

  @override
  String get mapping_confirm_body2 => '建图时只能用摇杆开，自动限速 0.25 m/s、0.6 rad/s';

  @override
  String get mapping_confirm_body3 => '每块地方来回走两遍，最后回到起点附近';

  @override
  String get mapping_confirm_body4 => '没保存之前断电或重启，这次建的图会丢';

  @override
  String get mapping_start => '开始建图';

  @override
  String get mapping_switching => '正在切换模式…';

  @override
  String get mapping_switching_note => '失败会自动退回导航模式，并在这里提示原因';

  @override
  String mapping_banner(Object time) {
    return '建图模式 · 已开 $time · 限速 0.25 m/s';
  }

  @override
  String get mapping_tip => '每块地方来回走两遍；最后回到起点附近，地图会自己对齐';

  @override
  String get mapping_cancel => '放弃建图';

  @override
  String get mapping_save => '保存地图';

  @override
  String get mapping_finish => '完成，开始导航';

  @override
  String get mapping_continue => '继续建图';

  @override
  String get mapping_name_label => '地图名';

  @override
  String get mapping_save_hint => '保存要几秒到几十秒，期间先别开车。保存后可以继续建，也可以直接开始导航。';

  @override
  String get mapping_saving => '正在保存…';

  @override
  String get mapping_name_empty => '地图名不能为空';

  @override
  String get mapping_name_reserved => '\"map\" 是保留名，换一个';

  @override
  String get mapping_name_invalid => '地图名不能含 /、.. 或空格';

  @override
  String get mapping_name_exists => '已经有一张叫这个名字的地图了，换一个';

  @override
  String mapping_saved_title(Object name) {
    return '地图「$name」已保存';
  }

  @override
  String get mapping_saved_finish_desc =>
      '完成，开始导航：切回导航模式并用这张新图。车现在的位置会自动带过去，不用重定位';

  @override
  String get mapping_saved_continue_desc => '继续建图：留在建图模式补漏，补完要用新名字再存一次';

  @override
  String get mapping_cancel_title => '放弃这次建图？';

  @override
  String get mapping_cancel_body => '没保存的部分会丢掉。回到原来的地图后，要在 APP 上重定位一次。';

  @override
  String mapping_nav_ready(Object name) {
    return '已切到新地图「$name」，导航已就绪';
  }

  @override
  String get mapping_no_points_hint =>
      '这张图还没有点位：点右边的地图编辑，先加 HOME，再加要去的点。加好之前召唤、归位用不了。';

  @override
  String get mapping_need_reloc => '已回到导航模式。车的位置没带过来，请先重定位';

  @override
  String get mapping_robot_stopped => '已停车';

  @override
  String get mapping_entering => '正在进入建图模式';

  @override
  String get mapping_step_stop => '停止导航、任务层和定位';

  @override
  String get mapping_step_start => '启动建图程序';

  @override
  String get mapping_step_map => '等待第一帧地图';

  @override
  String get mapping_switch_failed => '进入建图失败';

  @override
  String get mapping_recovering => '正在恢复导航模式…';

  @override
  String get mapping_recovered => '已恢复导航模式，请先重定位';

  @override
  String get mapping_recovery_failed => '恢复导航失败，请检查机器人日志';

  @override
  String get mapping_ready => '建图已就绪';
}
