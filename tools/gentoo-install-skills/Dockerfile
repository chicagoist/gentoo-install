# CI and demo image. The container cannot read host disks or replace a Gentoo
# base system; use it only for tests and examples.
FROM perl:5.40-slim

WORKDIR /opt/gentoo-install-skills

COPY . .

RUN chmod +x scripts/*.pl tests/smoke.sh \
    && sh tests/smoke.sh

CMD ["sh", "tests/smoke.sh"]
