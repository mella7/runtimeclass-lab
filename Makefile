SHELL := bash
.DEFAULT_GOAL := help

# Everything runs one step at a time on purpose. Don't use -j here.
.NOTPARALLEL:

.PHONY: help up cluster gvisor urunc inspect policy bench down lint \
        experiments exp-handler exp-kernel exp-overhead exp-restart exp-trap exp-crun

help:
	@echo "make up            cluster + gVisor + urunc (urunc needs /dev/kvm)"
	@echo "make inspect       handlers, shims, process trees"
	@echo "make policy        sandbox-required namespace, refused vs accepted Pod"
	@echo "make experiments   run every experiment in experiments/"
	@echo "make exp-<name>    handler kernel overhead restart trap crun"
	@echo "make bench         startup timing -> results/startup.csv"
	@echo "make down          delete the cluster"
	@echo "make lint          shellcheck + yamllint"

up: cluster gvisor urunc

cluster:
	./scripts/00-create-cluster.sh
gvisor:
	./scripts/10-install-gvisor.sh
urunc:
	@if [ -e /dev/kvm ]; then ./scripts/20-install-urunc.sh; else echo "no /dev/kvm, skipping urunc"; fi
inspect:
	./scripts/30-inspect.sh
policy:
	./scripts/35-policy-demo.sh
bench:
	./scripts/40-startup-bench.sh
down:
	./scripts/99-cleanup.sh

experiments: inspect policy exp-handler exp-kernel exp-overhead exp-restart exp-trap exp-crun

exp-handler:
	./experiments/01-wrong-handler.sh
exp-kernel:
	./experiments/02-whose-kernel.sh
exp-overhead:
	./experiments/03-overhead-in-cgroups.sh
exp-restart:
	./experiments/04-restart-containerd.sh
exp-trap:
	./experiments/05-policy-trap.sh
exp-crun:
	./experiments/06-crun-same-shim.sh

lint:
	shellcheck -x scripts/*.sh experiments/*.sh
	yamllint -d relaxed kind manifests .github
