# Constrain the 50 MHz clock port to 50 MHz (20ns period)
create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]

# Automatically derive PLL clocks
derive_pll_clocks

# Handle clock domain crossing uncertainty automatically
derive_clock_uncertainty