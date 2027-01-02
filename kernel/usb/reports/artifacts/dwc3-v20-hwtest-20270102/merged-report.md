# dwc3 v20 WP3 Hardware Test Report — **PASS** (13/13)

## Session Provenance

| Session | boot_id | uts | rows | span | passed | trusted |
|---|---|---|---|---|---|---|
| primary | `ce8b8eb6-e4e2-4773-acc2-8d7749907265` | `7.4.0-dwc3v20-hwtest+` | 181 | 100.3 s | 11/13 | yes |
| supplement-1 | `c1326cc7-70ee-44aa-988b-57bffcddcd69` | `7.4.0-dwc3v20-hwtest+` | 423 | 232.98 s | 11/12 | yes |

Merged checks from trusted supplemental single-boot session(s): `C1S_short_device`, `C2L_long_host`

## Acceptance Matrix

| Check | Verdict | Source | Detail |
|---|---|---|---|
| `V0_identity` | **PASS** | primary | uts=7.4.0-dwc3v20-hwtest+, single boot_id=ce8b8eb6-e4e2-4773-acc2-8d7749907265, 3 usb_role switches ready, mux=['muxchip0'] |
| `C1L_long_device` | **PASS** | primary | port0 device (gpio29=out low, UDC configured): 73 samples (first up=16.66s, speeds=['high-speed'], devs=-) |
| `C1S_short_device` | **PASS** | supplement (`c1326cc7…`) | port1 device (gpio29=out high, UDC configured): 7 samples (first up=82.70s, speeds=['high-speed'], devs=-) |
| `C2L_long_host` | **PASS** | supplement (`c1326cc7…`) | port0 host (gpio29=out low, USB enumerated): 47 samples (first up=21.27s, speeds=-, devs=['2-1(24a9:205a@5000)']) |
| `C2S_short_host` | **PASS** | primary | port1 host (gpio29=out high, USB enumerated): 22 samples (first up=69.98s, speeds=-, devs=['1-1(24a9:205a@480)']) |
| `C3_gpio29_tracking` | **PASS** | primary | GPIO29 toggled 2 times across out low/out high with 0 steady-state contradictions |
| `C4_swap_long_to_short` | **PASS** | primary | 1 clean port0 -> detach -> port1 swap(s) |
| `C4_swap_short_to_long` | **PASS** | primary | 1 clean port1 -> detach -> port0 swap(s) |
| `C5a_overlap_ebusy` | **PASS** | primary | 1 dual-partner overlap window(s) and 2 usb_hs_mux_set_role() -> -EBUSY (-16) return(s) |
| `C5b_overlap_undisturbed` | **PASS** | primary | Active owner session stayed undisturbed across 1 overlap window(s) |
| `C5c_no_live_handover` | **PASS** | primary | Waiting peer did not auto-takeover on owner unplug, and cleanly took over after independent detach + reattach |
| `C6_stability` | **PASS** | primary | 0 panic/Oops/BUG, 0 non-display WARNING, 0 usb-hs-mux/dwc3 errors (expected display vblank WARNs=111, benign ep3in=1) |
| `C7_production_recovery` | **PASS** | primary | Recovered to 7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb (boot_id=780817b5-d255-403c-b6c3-d72a522dd555, slot=_b, pstore=0) |

## Telemetry Summary

- `watch.tsv`: 181 rows (100.3 s span)
- `dmesg` USB device enumeration lines: 1
- `kprobe.log`: 112 events in 8 burst group(s) (6 mux-only / non-reinit group(s))
- Total `-EBUSY` (`-16`) returns across session(s): 7
- Key probe counts: `__dwc3_set_mode`=9, `dwc3_core_soft_reset`=2, `dwc3_gadget_exit`=1, `dwc3_gadget_init`=1, `dwc3_host_exit`=1, `dwc3_host_init`=1, `dwc3_qcom_set_role_notifier`=9, `dwc3_set_prtcap`=2, `dwc3_set_role`=10, `mux_control_deselect`=2, `mux_control_select_delay`=2, `mux_control_select_delay_ret`=2, `mux_gpio_set`=2, `usb_hs_mux_set_role`=12, `usb_hs_mux_set_role_ret`=12, `usb_role_switch_set_role`=22, `usb_role_switch_set_role_ret`=22
