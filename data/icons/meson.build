scalable_dir = join_paths('hicolor', 'scalable', 'apps')
install_data(
  join_paths(scalable_dir, ('@0@.svg').format(application_id)),
  install_dir: join_paths(get_option('datadir'), 'icons', scalable_dir),
  rename: '@0@.svg'.format(application_id)
)

symbolic_dir = join_paths('hicolor', 'symbolic', 'apps')
install_data(
  join_paths(symbolic_dir, ('org.gnome.Boxes-symbolic.svg')),
  install_dir: join_paths(get_option('datadir'), 'icons', symbolic_dir),
  rename: '@0@-symbolic.svg'.format(application_id)
)
