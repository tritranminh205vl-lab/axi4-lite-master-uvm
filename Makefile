.PHONY: test eda
test:
	bash scripts/run.sh
eda:
	python3 scripts/eda.py

.PHONY: test-v2 eda-v2
test-v2:
	bash scripts/v2.sh
eda-v2:
	python3 scripts/eda2.py
