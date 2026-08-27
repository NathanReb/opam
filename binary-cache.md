# Opam binary cache

## How it should work

When a relocatable package, with all it's real deps relocatable, is first
built, it's installed andi the installed filed are copied to central opam cache,
identified by a hash of its dependency cone. For each package we consider name,
version, sources (url.src or url.checksum, git revision for git URLs, etc...),
build instructions.

When later trying to install same pkg.version, dependency cone is hashed again
and if there's a match, we create hard links to cached files in the current
switch (or copy them over on Windows).

If not: build it from sources as usual.

## Things to consider

### local pins

These need to be carefully handled as we can't rely solely on their metadata
to reliably compute a cache entry hash. We cannot always use the revision
(rsync pin or VCS pins that include untracked files/modif) and have to hash
the source directory sometimes.

Those might not be included in the very first version.

### Hard links vs Symlinks

Symlinks can be dangerous as they could lead to errors when a program looks up
relative paths, depending on whether it fully resolves its own path or not.
Fully resolving one's full path could lead it to a cache folder which won't
have what it might be looking for.

Hard links should solve that while still allowing saving space.

## Ideas for extensions

### Options to favor cached version over latest version

This could be done manually by not running `opam update` but in the long run
we might want to add options to influence the solver's output in favor of
already cached packages.

Note that the solver doesn't know about some of the information that can
still make you miss the cached version such as updated sources or build
instructions so one could both get an older version and still have to build
it.

## Issues discovered during development

### Cache only "pure" installs

packages whose .changes file contains file modification cannot easily be cached.
Modified files could have different initial states in the target switch than in
the switch the cached files were initially installed.
For this to work we'd have to keep some sort of patch to apply.
This all feels like a lot of troubles for something that barely, if ever,
happens.

It's important to note that the recorded changes don't necessarily reflect the
installation itself but rather a combination of the installation and the switch
state when it happens. For example a package with a pure .install installation
could write a file that happened to exist beforehand in the switch. From the
package's perspective, it just "wants" to write a new file to the switch but
from the switch perspective, the installed modified the file because it had a
pre-existing state.
Refusing to cache such installs seems unnecessary though it can only properly be
detected when processing pure .install, from commands it's impossible to
reliably tell whether the install purposefully modified a file it expected to
find there or simply overwrote it inadvertently.

### Concurrent installs could cause troubles with the cache

Since ocaml builds can be relocatable but not reproducible, a scenario where two
switches 1 and 2 respectively install A and B + A (B depends on A here)concurrently.
If B and A in both switch share the same build id, it could lead to the following
situation, assuming neither of A or B are in the cache before:
1. Switch 1 builds A, let's call the resulting binaries A1
2. Switch 2 builds A, let's call the resulting binaries A2
3. Switch 1 installs A1 and stores A1 in the cache
4. Switch 2 installs A2 but does not store it in the cache, the buildid is
   already there.
5. Switch 2 builds B2
6. Switch 2 installs B2 and stores it in the cache

The cache now contains B2 and A1, if you later want to install B and get a cache
hit, you'll install A1 and B2 which are potentially incompatible.

This might be solved by identifying each package origin (i.e. where it was built
or restored from). You then need checks that the origin matches along with the
build id. A bit of an annoyance but it needs to be worked out.

As a matter of fact it's not even a matter of concurrency, it can happen with
pre-existing switch (before cache) or if the cache was enabled/disabled.

To fix this we suggets doing the following:
1. enable cache per switch, old switch have the cache disabled, new have it
   enabled. Flags can be used to configure it when creating a switch. A switch
   cache state can be swapped but all packages need to be reinstalled then.
   Potentially, you could disable it on a switch for free but enabling it causes
   a full rebuild.
2. per build-id locks on the cache should work fine for race conditions.
