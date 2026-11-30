PODMAN=podman

CONFS:=$(patsubst kalico/test/configs/%.config,%,$(wildcard kalico/test/configs/*.config))

DICTS:=$(foreach x,$(CONFS),dicts/$x.dict)

KALICO_VERSION:=$(shell git -C $(CURDIR)/kalico describe --always --long --tags)

all: dicts.tar.zstd

SHELL=/bin/bash

ifneq ($(wildcard /sys/fs/selinux),)
  SELINUX_SUPPORT:=y
else
  SELINUX_SUPPORT:=
endif


dicts.tar.zstd: $(DICTS) kalico.timestamp
	tar -c -v --zstd \
		--owner build:1000 --group build:1000 --mode u=rwX,go=rX \
		--mtime @$(file < kalico.timestamp) \
		--no-acls $(if $(SELINUX_SUPPORT),--no-selinux,) --no-xattrs \
		--format ustar \
		-f $@ dicts/

containerenv: buildarea.container
	[[ -d $(CURDIR)/dicts ]] || mkdir $(CURDIR)/dicts
	$(PODMAN) run --rm -it --userns keep-id \
		-v $(CURDIR)/kalico:/mnt/kalico:O \
		-v $(CURDIR)/scripts:/mnt/scripts:ro,z \
		-w $(CURDIR)/dicts:/mnt/dicts:rw,z \
		-w /mnt \
		$(file < buildarea.container)

dicts/%.dict: kalico/test/configs/%.config | buildarea.container
	[[ -d $(CURDIR)/dicts ]] || mkdir $(CURDIR)/dicts
	$(PODMAN) run --rm --userns keep-id \
		-v $(CURDIR)/kalico:/mnt/kalico:O \
		-v $(CURDIR)/scripts:/mnt/scripts:ro,z \
		-v $(CURDIR)/dicts:/mnt/dicts:rw,z \
		-w /mnt \
		-e FAKE_GIT_DESCRIBE=$(KALICO_VERSION) \
		$(file < buildarea.container) \
		./scripts/makedict $* ./dicts

%.container: %.container.d/Containerfile
	$(PODMAN) build $*.container.d --iidfile $@

%.timestamp: .git/modules/%/HEAD
	git -C $*  show --no-patch --format=%ct HEAD > $@

clean:
	rm -f *.container *.timestamp dicts/*.dict dicts.tar.zstd

.PHONY: all containerenv clean
