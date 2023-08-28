sources = files() 
subdir('ui')

sources += [
  'main.vala',
  'application.vala',
]

executable('gnome-boxes', sources,
  dependencies: dependencies,
       install: true,
  include_directories: config_h_dir,
)
