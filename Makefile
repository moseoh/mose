# Include the default user install when invoked from a non-login shell.
export PATH := $(PATH):$(HOME)/.blood/bin

.PHONY: verify spec harness integration integration-apply
.PHONY: embed
embed:
	sh dev/embed.sh > installer.blood

verify:
	sh dev/embed.sh | cmp - installer.blood
	env blood check
	env blood test
	env blood lint --dead
	$(MAKE) harness

spec:
	env blood map --kind test --all

harness:
	cd dev/harness && blood check && blood lint --dead
	cd dev/harness && BLOOD_NO_VERDICT_CACHE=1 blood test
	cd dev/harness && blood run -- ../..

# Opt-in: these targets use the real local Docker engine, never CI fixtures.
integration:
	bash dev/integration.sh plan

integration-apply:
	bash dev/integration.sh apply
