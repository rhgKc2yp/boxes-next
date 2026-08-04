sources += files(
  'collection-page.vala',
  'console-page.vala',
  'display-page.vala',
  'error-page.vala',
  'machine-actions-menu.vala',
  'memory-row.vala',
  'window.vala',
)

subdir('help')
subdir('creator')
subdir('properties')

blueprints = custom_target(
  input: files(
    'creator/machine-creator-dialog.blp',
    'creator/os-row.blp',
    'creator/os-selection-page.blp',

    'help/help-page.blp',

    'properties/base-properties-page.blp',
    'properties/machine-properties-dialog.blp',
    'properties/configuration-page.blp',
    'properties/devices-page.blp',
    'properties/general-page.blp',
    'properties/network-page.blp',
    'properties/snapshot-page.blp',
    'properties/snapshots-page.blp',
    'properties/storage-page.blp',
    'properties/troubleshoot-page.blp',
    'properties/xml-editor-page.blp',

    'collection-page.blp',
    'collection-item.blp',
    'console-page.blp',
    'display-page.blp',
    'error-page.blp',
    'global-menu.blp',
    'machine-actions-menu.blp',
    'memory-row.blp',
    'shortcuts-dialog.blp',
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
  dependencies: [blueprints, metainfo_file],
  source_dir: [meson.current_build_dir(), meson.current_source_dir()],
)
