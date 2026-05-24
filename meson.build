project('gnome-boxes', ['c', 'vala'],
          version: '51.alpha.1',
    meson_version: '>= 1.4.0',
  default_options: [ 'warning_level=2', 'werror=false', ],
)

i18n = import('i18n')
gnome = import('gnome')
valac = meson.get_compiler('vala')
blueprint_compiler = find_program('blueprint-compiler')

src_dir = join_paths(meson.project_source_root(), 'src')

# Dependencies
dependencies = [
  dependency ('libmks-1'),
  dependency ('libvirt-gconfig-1.0', version: '>= 4.0.0'),
  dependency ('libvirt-gobject-1.0', version: '>= 4.0.0'),
  dependency ('libosinfo-1.0', version: '>= 1.11.0'),
  dependency('gtk4'),
  dependency('gtksourceview-5'),
  dependency ('gio-2.0'),
  dependency ('gio-unix-2.0'),
  dependency('libadwaita-1', version: '>= 1.4.alpha'),
  dependency('libxml-2.0'),
  dependency('vte-2.91-gtk4', version: '>= 0.75.0'),
  dependency ('spice-client-glib-2.0'),
  valac.find_library ('posix'),
  valac.find_library ('spice-client-glib-2.0'),
]

application_id = 'org.gnome.Boxes'
if get_option('profile') == 'devel'
  application_id += '.Devel'
endif

config = configuration_data()
config.set_quoted('APPLICATION_ID', application_id)
config.set_quoted('COMMIT', '@VCS_TAG@')
config.set_quoted('VERSION', meson.project_version())
config.set_quoted('GETTEXT_PACKAGE', meson.project_name())
config.set_quoted('LOCALEDIR', join_paths(get_option('prefix'), get_option('localedir')))
config_h_dir = include_directories('.')
config_h = declare_dependency(
  sources: vcs_tag(
    command: ['git', 'rev-parse', '--short', 'HEAD'],
    fallback: get_option('profile') != 'default'? 'devel' : 'stable',
    input: configure_file (
      output: 'config.h.in',
      configuration: config,
    ),
    output: 'config.h'
  )
)

subdir('data')
subdir('src')
if get_option('docs').enabled()
  subdir('docs')
endif
subdir('po')

gnome.post_install(
     glib_compile_schemas: true,
    gtk_update_icon_cache: true,
  update_desktop_database: true,
)
