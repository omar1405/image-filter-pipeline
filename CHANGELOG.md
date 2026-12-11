# Changelog

## 2.0.0 (2026)

- Rewritten as a standalone, parameterized block with the shared streaming
  interface (`s_valid`, `s_sof`, `s_data` in; `m_valid`, `m_sof`, `m_eof` out).
- In the thesis the three filters were wired into one fixed top level. Here the chain is a parameter.
- Added the Python model, the self-checking regression (62 configurations),
  a Verilator lint, CI, and Vivado, Quartus and Design Compiler PPA scripts.

## 1.0.0 (2023)

- First version, written for my BEng final-year project at Universiti Teknologi
  Malaysia.
