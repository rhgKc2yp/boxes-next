sources = [
  'main.vala',
  'application.vala',
  'window.vala',
]

sources += gnome.compile_resources('gnome-boxes-resources',
  'gnome-boxes.gresource.xml',
  c_name: 'gnome_boxes'
)

executable('gnome-boxes', sources,
  dependencies: dependencies,
       install: true,
  include_directories: config_h_dir,
)
