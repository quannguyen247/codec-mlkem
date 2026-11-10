# ML-KEM Codec Implementation Signoff

## 1. Purpose

This document defines evidence required to claim FPGA or ASIC implementation
readiness for the RTL specified by [SPEC.md](../SPEC.md). It is a checklist and
release contract. It does not report completed signoff.

Current status:

| Area | Status |
| --- | --- |
| KV260/K26 part, board files, and tool version | `TBD` |
| OOC constraints and reports | `UNVERIFIED` |
| Integrated FPGA implementation | `UNVERIFIED` |
| Fully routed timing/DRC/power | `UNVERIFIED` |
| ASIC PDK, libraries, corners, and tools | `TBD` |
| ASIC synthesis through physical signoff | `UNVERIFIED` |

No `.xdc`, `.sdc`, project, or implementation script is present in this
repository.

## 2. Common release baseline

Before either flow, the release owner shall freeze and record:

- RTL/file-list revision and cryptographic hashes;
- top module(s) and parameter/configuration set;
- generated-clock, reset, and I/O assumptions;
- verification closure report from
  [VERIFICATION_PLAN.md](VERIFICATION_PLAN.md);
- approved lint/CDC/RDC/timing/DRC waivers;
- tool names, versions, command lines, scripts, and environment;
- reproducible build instructions and artifact manifest.

All warnings shall be classified. A successful command exit alone is not
signoff evidence.

## 3. FPGA target and flows

The intended evaluation platform is AMD Kria KV260 using its K26 device. The
exact Vivado part string, speed grade, board definition, clock source, and tool
version shall be taken from the integration project and recorded; they are
`TBD` here.

### 3.1 Out-of-context flow

OOC runs shall be performed separately for:

- `compress_d`;
- `decompress_d`;
- `byte_encode_d`;
- `byte_decode_d`;
- any release integration wrapper.

For combinational tops, the flow shall use a virtual clock and explicit
input/output delay budgets, or equivalent bounded path constraints. An
unconstrained combinational synthesis result shall not be used as timing
evidence.

For clocked tops, constraints shall include:

- one primary clock on `clk`;
- explicit clock uncertainty appropriate to the selected stage;
- synchronous active-low reset semantics;
- input and output delay budgets or boundary timing constraints;
- no false path or multicycle path without design-level justification.

OOC timing is an interface budget result and shall not be presented as
integrated KV260 timing closure.

### 3.2 Integrated KV260 flow

The integration project shall define:

- K26 part/board and PL clock source;
- reset generation and synchronous deassertion at the IP clock;
- stream adapters, buffering, and any AXI/DMA wrapper;
- pin and board constraints where applicable;
- processor/software test method and bitstream/package generation;
- on-board known-answer and stress tests.

Integration shall preserve the native ready/valid semantics and shall not
assume a fixed codec completion latency.

### 3.3 FPGA analysis gates

Required evidence:

1. **Elaboration/lint:** no unresolved references, inferred latches,
   width/sign errors, combinational loops, or unreviewed high-severity warnings.
2. **CDC/RDC:** OOC report confirming a single clock domain and classified reset
   behavior; integrated reports covering wrapper crossings and reset release.
3. **Synthesis:** hierarchical utilization, inferred primitive report, critical
   path report, and warning review.
4. **Resource audit:** LUT, FF, carry, DSP, BRAM, URAM, and distributed-RAM
   usage. The constant divider in `compress_d` shall be inspected for actual
   mapping; zero DSP use shall not be assumed.
5. **Implementation:** place, physical optimization, and route complete with no
   unrouted or partially routed nets.
6. **STA:** all intended clocks and endpoints constrained; setup/hold pulse-width
   checks pass for all required corners; WNS/TNS/WHS/THS and unconstrained-path
   count archived.
7. **DRC/methodology:** zero unwaived errors/critical warnings, with each waiver
   technically justified.
8. **Power:** vector-based or activity-annotated estimate with clock rate,
   voltage, temperature, toggle assumptions, static/dynamic split, and thermal
   context recorded.
9. **Hardware test:** bitstream identity, board image/software revision, test
   vectors, result log, and observed clock/error status archived.

Target frequency and resource budgets are `TBD`; they shall be requirements
before optimization or signoff, not selected after observing results.

## 4. ASIC flow

The ASIC flow is tool neutral. Foundry, node, PDK revision, standard-cell and
memory libraries, voltage domains, operating conditions, and package assumptions
are `TBD`.

### 4.1 Front-end signoff

- Compile/elaborate all release configurations.
- Run coding-rule, semantic, connectivity, and synthesizability lint.
- Run CDC and RDC analysis with reviewed constraints and waivers.
- Define clocks, uncertainty, I/O budgets, max transition/capacitance/fanout,
  case analysis, operating modes, and exceptions.
- Synthesize with reports for area, timing, power, arithmetic mapping, and
  high-fanout/reset structures.
- Run RTL-to-gate logical equivalence checking for every released netlist.
- Run gate-level simulation only for risks not closed by LEC/STA; any SDF run
  shall document timing corner and annotation coverage.

### 4.2 DFT expectations

The release architecture shall define:

- scan strategy, scan clocks/resets, test mode, and lockup requirements;
- handling of the codec state registers and counters;
- test points or X-bounding if needed;
- ATPG fault models and coverage targets, which are `TBD` by product;
- at-speed test requirements;
- MBIST only if memories are introduced by integration or implementation.

Post-scan equivalence, DFT rule checks, ATPG reports, and untested-fault analysis
shall be archived. DFT logic shall not alter functional reset or ready/valid
behavior.

### 4.3 Physical design and signoff

For a hardened implementation:

- floorplan, power grid, placement, clock-tree synthesis, routing, and
  engineering-change-order history shall be reproducible;
- extracted parasitics shall feed MMMC setup/hold and signal-integrity STA;
- all modes/corners shall meet approved timing limits with no unreviewed
  exceptions;
- physical verification shall include foundry-required DRC, LVS, antenna, and
  density checks;
- IR drop, electromigration, noise/crosstalk, and reliability checks shall meet
  project limits;
- vector-based power analysis shall include representative codec activity and
  state its workload assumptions.

For soft-IP delivery, the owner shall instead provide characterized synthesis
constraints, interface budgets, and integration guidance; foundry physical
signoff remains the integrator's responsibility.

## 5. Security implementation review

Implementation review shall confirm and document:

- whether arithmetic maps to data-dependent or variable-latency structures;
- whether stalls, shared resources, or wrapper arbitration create observable
  timing variation;
- retention of the 24-bit bit buffer after completion;
- reset/zeroization behavior and whether additional clearing is required;
- whether placement, routing, masking, balancing, redundancy, or fault sensors
  are in scope.

Passing timing and DRC does not establish side-channel or fault resistance.
Such claims require a separate threat model, implementation, laboratory
methodology, and evidence.

## 6. Release artifacts

### 6.1 FPGA

- frozen RTL and file list;
- XDC and build scripts;
- synthesis/utilization and CDC/RDC reports;
- routed design checkpoint and bitstream/package where permitted;
- route status, STA, DRC/methodology, and power reports;
- hardware test software, vectors, and logs;
- waiver register and known limitations.

### 6.2 ASIC

- frozen RTL/file list, SDC, UPF/CPF if applicable, and waiver files;
- synthesis and scan netlists, LEC reports, ATPG collateral;
- MMMC setup, parasitic, and report configuration;
- STA, power, CDC/RDC, DFT, and physical-verification reports;
- for hard IP: GDSII/OASIS, LEF, Liberty, extracted views, and integration
  abstract as required by the consuming flow;
- release manifest with checksums and tool versions.

## 7. Signoff decision

A target may be marked `SIGNED OFF` only when every applicable gate has
reviewed evidence and all deviations have approved waivers. Simulation-only,
post-synthesis-only, or unrouted results shall be labeled accordingly and shall
not be reported as routed timing, power, or production readiness.
