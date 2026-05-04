valadoc = find_program('valadoc', required: true)
python3 = find_program('python3', required: true)

valadoc_pkgs = []
foreach dep : dependencies
  valadoc_pkgs += '--pkg=' + dep.name()
endforeach

vala_sources = []
foreach source : sources
  vala_sources += source.full_path()
endforeach

foreach source : libvm_sources
  vala_sources += source.full_path()
endforeach

docs_public = join_paths(meson.current_source_dir(), 'public')
generate_docs_py = join_paths(meson.current_source_dir(), 'generate-docs.py')

custom_target(
  'generate-docs',
  input: vala_sources,
  output: 'valadoc.stamp',
  # Valadoc writes under docs/public in the source tree; Ninja only tracks this stamp in
  # the build dir, so deleting docs/public leaves a stale stamp and "ninja" will skip docs.
  build_always_stale: true,
  depend_files: files('generate-docs.py'),
  command: [
    python3,
    generate_docs_py,
    '--stamp', '@OUTPUT@',
    '--docs-public', docs_public,
    '--',
    valadoc,
    '-o', docs_public,
    '--force',
    '--package-name=Boxes',
    '--package-version=' + meson.project_version(),
    '--pkg=config',
    '--vapidir=' + src_dir,
    valadoc_pkgs,
    '@INPUT@',
  ],
  build_by_default: true,
)
