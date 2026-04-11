sources += files(
  'machine-creator-dialog.vala',
  'collection-page.vala',
  'console-page.vala',
  'display-page.vala',
  'error-page.vala',
  'machine-actions-menu.vala',
  'memory-row.vala',
  'os-row.vala',
  'os-selection-page.vala',
  'machine-properties-dialog.vala',
  'window.vala',
)

blueprints = custom_target(
  input: files(
    'machine-creator-dialog.blp',
    'collection-page.blp',
    'collection-item.blp',
    'console-page.blp',
    'display-page.blp',
    'error-page.blp',
    'global-menu.blp',
    'machine-actions-menu.blp',
    'memory-row.blp',
    'os-row.blp',
    'os-selection-page.blp',
    'machine-properties-dialog.blp',
    'window.blp',
  ),
  output: '.',
  command: [
    blueprint_compiler,
    'batch-compile',
    '@OUTPUT@',
    '@CURRENT_SOURCE_DIR@',
    '@INPUT@',
  ],
)

gresource_conf = configuration_data()
gresource_conf.set('appid', application_id)
gresource = gnome.compile_resources('gnome-boxes-resources',
  configure_file(
    input: 'gnome-boxes.gresource.xml.in',
    output: 'gnome-boxes.gresource.xml',
    configuration: gresource_conf,
  ),
  c_name: 'gnome_boxes',
  export: true,
  dependencies: blueprints,
  source_dir: meson.current_build_dir(),
)
