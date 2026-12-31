# Changelog

## [0.17.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.16.0...v0.17.0) (2026-12-31)


### Features

* **nexus:** declare the Galaxy and OpenTofu registry proxies ([#39](https://github.com/jpe-opentofu/tf-homelab-apps/issues/39)) ([7a6faaf](https://github.com/jpe-opentofu/tf-homelab-apps/commit/7a6faaf833dd1df410e4dfcb4377816a1149d28e))

## [0.16.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.15.0...v0.16.0) (2026-12-30)


### Features

* **inventory:** publish guest sizing and storage ([507b305](https://github.com/jpe-opentofu/tf-homelab-apps/commit/507b305ca2275f7408165b6938a0badd89089e52))
* **inventory:** publish size and storage of each guest ([#46](https://github.com/jpe-opentofu/tf-homelab-apps/issues/46)) ([507b305](https://github.com/jpe-opentofu/tf-homelab-apps/commit/507b305ca2275f7408165b6938a0badd89089e52))

## [0.15.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.14.0...v0.15.0) (2026-12-27)


### Features

* **biz-nexus:** accept declared ingress rules ([#44](https://github.com/jpe-opentofu/tf-homelab-apps/issues/44)) ([7ab6389](https://github.com/jpe-opentofu/tf-homelab-apps/commit/7ab6389c70a3c639bcedac6934892b7552651ea2))

## [0.14.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.13.0...v0.14.0) (2026-12-27)


### Features

* **biz-nexus:** publish the guest to the shared inventory and accept declared egress ([#42](https://github.com/jpe-opentofu/tf-homelab-apps/issues/42)) ([39465f9](https://github.com/jpe-opentofu/tf-homelab-apps/commit/39465f97433dd6da50db5924b438819e1a994a31))

## [0.13.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.12.0...v0.13.0) (2026-12-27)


### Features

* **library:** declare the offline library guests ([#40](https://github.com/jpe-opentofu/tf-homelab-apps/issues/40)) ([e9c27e0](https://github.com/jpe-opentofu/tf-homelab-apps/commit/e9c27e0e27da329e26a67e54dc6990655875e29d))

## [0.12.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.11.1...v0.12.0) (2026-12-26)


### Features

* add Nexus package cache guest ([#35](https://github.com/jpe-opentofu/tf-homelab-apps/issues/35)) ([0937e41](https://github.com/jpe-opentofu/tf-homelab-apps/commit/0937e412443172280875037cef630c29b72c1759))

## [0.11.1](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.11.0...v0.11.1) (2026-12-26)


### Bug Fixes

* **biz-docker:** keep a device that the converge attached to a guest ([#36](https://github.com/jpe-opentofu/tf-homelab-apps/issues/36)) ([3a170b8](https://github.com/jpe-opentofu/tf-homelab-apps/commit/3a170b8d348f9a22e7c8e4819814ac076bc7635e))

## [0.11.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.10.1...v0.11.0) (2026-12-24)


### Features

* **ci:** run the OpenTofu tests with the shared workflow ([#33](https://github.com/jpe-opentofu/tf-homelab-apps/issues/33)) ([574c427](https://github.com/jpe-opentofu/tf-homelab-apps/commit/574c42734532dd48eb05fde93a45b7ed16b477c1))

## [0.10.1](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.10.0...v0.10.1) (2026-12-23)


### CI

* keep the OpenTofu version the deployment tests need ([#31](https://github.com/jpe-opentofu/tf-homelab-apps/issues/31)) ([fd7a4b3](https://github.com/jpe-opentofu/tf-homelab-apps/commit/fd7a4b3808b161d8d75f61346801761927dcfb25))

## [0.10.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.9.0...v0.10.0) (2026-12-22)


### Features

* **biz-docker:** drop undeclared outbound traffic ([#24](https://github.com/jpe-opentofu/tf-homelab-apps/issues/24)) ([ada6abc](https://github.com/jpe-opentofu/tf-homelab-apps/commit/ada6abc74144f852c24b88c229c0845934d3bc2f))

## [0.9.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.8.0...v0.9.0) (2026-12-22)


### Features

* **biz-docker:** let each app declare its own secrets and build host ([#23](https://github.com/jpe-opentofu/tf-homelab-apps/issues/23)) ([f32ec7f](https://github.com/jpe-opentofu/tf-homelab-apps/commit/f32ec7f1bc426b1fc850bbfd21014c650773b582))


### Bug Fixes

* **biz-docker:** keep declared HTTPS out of private ranges ([#20](https://github.com/jpe-opentofu/tf-homelab-apps/issues/20)) ([3ec2a8d](https://github.com/jpe-opentofu/tf-homelab-apps/commit/3ec2a8daa3c993b6f33b5e789e9df1c610a36c88))

## [0.8.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.7.0...v0.8.0) (2026-12-22)


### Features

* **biz-docker:** let a guest declare HTTPS out ([#18](https://github.com/jpe-opentofu/tf-homelab-apps/issues/18)) ([3ef105d](https://github.com/jpe-opentofu/tf-homelab-apps/commit/3ef105dfa1fa18a69a31e0ec750f3f09e716765e))

## [0.7.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.6.0...v0.7.0) (2026-12-22)


### Features

* **biz-docker:** declare each guest's outbound destinations ([#15](https://github.com/jpe-opentofu/tf-homelab-apps/issues/15)) ([6874f4c](https://github.com/jpe-opentofu/tf-homelab-apps/commit/6874f4ca0b42c445c8942f3bca08073991313cda))
* **inventory:** publish the platform registry cache ([#17](https://github.com/jpe-opentofu/tf-homelab-apps/issues/17)) ([57ba38c](https://github.com/jpe-opentofu/tf-homelab-apps/commit/57ba38c0182baacc1baca2194670167ea6caa89e))

## [0.6.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.5.0...v0.6.0) (2026-12-19)


### Features

* **biz-docker:** publish the platform apt cache URLs ([#12](https://github.com/jpe-opentofu/tf-homelab-apps/issues/12)) ([7ee785f](https://github.com/jpe-opentofu/tf-homelab-apps/commit/7ee785f8a769044c46887482479d90b2304daf9b))


### Bug Fixes

* **biz-docker:** create guests with API-token-settable features only ([#13](https://github.com/jpe-opentofu/tf-homelab-apps/issues/13)) ([f98a8b2](https://github.com/jpe-opentofu/tf-homelab-apps/commit/f98a8b21ab4803a4ef98228868093f2f9a161157))

## [0.5.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.4.0...v0.5.0) (2026-12-19)


### Features

* **biz-docker:** cap guest CPU time and weight ([#10](https://github.com/jpe-opentofu/tf-homelab-apps/issues/10)) ([57a95e5](https://github.com/jpe-opentofu/tf-homelab-apps/commit/57a95e5baeea584fe2564380d72b8ac5185d442e))

## [0.4.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.3.0...v0.4.0) (2026-12-19)


### Features

* **biz-docker:** publish the platform syslog frontend ports ([#8](https://github.com/jpe-opentofu/tf-homelab-apps/issues/8)) ([600d69d](https://github.com/jpe-opentofu/tf-homelab-apps/commit/600d69d01d56edd04b0b0d6ce9bcab64273dfd84))

## [0.3.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.2.0...v0.3.0) (2026-12-19)


### Features

* **biz-docker:** read provider credentials from OpenBao ([#6](https://github.com/jpe-opentofu/tf-homelab-apps/issues/6)) ([bfecba9](https://github.com/jpe-opentofu/tf-homelab-apps/commit/bfecba96151470cefa781282db0540fdd377be07))

## [0.2.0](https://github.com/jpe-opentofu/tf-homelab-apps/compare/v0.1.0...v0.2.0) (2026-12-19)


### Features

* **biz-docker:** add persistent data and secrets ([#3](https://github.com/jpe-opentofu/tf-homelab-apps/issues/3)) ([6451ba4](https://github.com/jpe-opentofu/tf-homelab-apps/commit/6451ba463a4b3274de594f3354627bad1727cd07))
* **biz-docker:** read desired state from a private JSON object ([#5](https://github.com/jpe-opentofu/tf-homelab-apps/issues/5)) ([582fafe](https://github.com/jpe-opentofu/tf-homelab-apps/commit/582fafe6b6b7ba21dbb0d0bfef114719d68766cd))

## 0.1.0 (2026-12-16)


### Features

* **apps:** add scoped infrastructure roots and plan selection ([#1](https://github.com/jpe-opentofu/tf-homelab-apps/issues/1)) ([38e9892](https://github.com/jpe-opentofu/tf-homelab-apps/commit/38e9892ef954557f7fb23418be0d05b684dfdd9b))
