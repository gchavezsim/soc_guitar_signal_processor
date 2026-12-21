-------------------------------------------------------------------------------
-- Title      : CSUN ECE 420 Final Project
-- Project    : I2S RX -> DSP -> TX Passthrough Testbench
-------------------------------------------------------------------------------
-- File       : testbench.vhd
-- Author     : Gerardo Chavez <gchavezsim@gmail.com>
-- Company    : CSUN
-- Created    : 2026-12-06
-- Last update: 2026-12-06
-- Platform   : Modelsim / Vivado Simulator
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
-- Description: Testbench for RX -> DSP -> TX top-level design. Validates
--              AXI configuration, serial I2S RX input streaming, DSP bypass,
--              and verifies BCLK/LRCLK periods and SDATA_OUT bit-accuracy.
-------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
library work;
use work.testing_pkg.all;

entity testbench is
end testbench;

architecture Behavioral of testbench is
  component top is
    Port (
      clk_in          : in  STD_LOGIC;
      reset           : in  STD_LOGIC;
      sw_enable       : in  STD_LOGIC;
      config_done_out : out STD_LOGIC;

      -- Audio Clocks & Data
      aud_mclk        : out STD_LOGIC;
      bclk            : out STD_LOGIC;
      lrclk           : out STD_LOGIC;
      sdata_out       : out STD_LOGIC;
      sdata_in        : in  STD_LOGIC;

      -- Troubleshooting / FIFO status
      sys_clk_out     : out STD_LOGIC;
      wr_count        : out STD_LOGIC_VECTOR(15 downto 0);
      rd_count        : out STD_LOGIC_VECTOR(15 downto 0);
      irq             : out STD_LOGIC;

      -- Gain input for signal processing block
      gain            : in  STD_LOGIC_VECTOR(15 downto 0)
    );
  end component;

  signal clk_in_tb          : STD_LOGIC := '0';
  signal reset_tb           : STD_LOGIC := '0';
  signal sw_enable_tb       : STD_LOGIC := '0';
  signal config_done_out_tb : STD_LOGIC;
  signal aud_mclk_tb        : STD_LOGIC;
  signal bclk_tb            : STD_LOGIC;
  signal lrclk_tb           : STD_LOGIC;
  signal sdata_out_tb       : STD_LOGIC;
  signal sdata_in_tb        : STD_LOGIC := '0';
  signal sys_clk_out_tb     : STD_LOGIC;
  signal wr_count_tb        : STD_LOGIC_VECTOR(15 downto 0);
  signal rd_count_tb        : STD_LOGIC_VECTOR(15 downto 0);
  signal irq_tb             : STD_LOGIC;
  signal gain_tb            : STD_LOGIC_VECTOR(15 downto 0) := (others => '0');

  type sample_array is array (0 to 1) of std_logic_vector(23 downto 0);
  constant expected_vals  : sample_array := (x"AAAAAA", x"AAAAAA");
  constant expected_vals2 : sample_array := (x"FFFFFF", x"5A5A5A");

  signal stop_stim : boolean := false;
begin

  DUT : top
    port map (
      clk_in          => clk_in_tb,
      reset           => reset_tb,
      sw_enable       => sw_enable_tb,
      config_done_out => config_done_out_tb,
      aud_mclk        => aud_mclk_tb,
      bclk            => bclk_tb,
      lrclk           => lrclk_tb,
      sdata_out       => sdata_out_tb,
      sdata_in        => sdata_in_tb,
      sys_clk_out     => sys_clk_out_tb,
      wr_count        => wr_count_tb,
      rd_count        => rd_count_tb,
      irq             => irq_tb,
      gain            => gain_tb
    );

  clk_gen(clk_in_tb, 125.0e6);

  reset_process : process
  begin
    reset_tb <= '0';
    wait for 50 ns;
    reset_tb <= '1';
    wait for 100 ns;
    reset_tb <= '0';
    wait;
  end process;

  -- Continuously stream 24-bit Left/Right words onto sdata_in_tb once configured
  sdata_in_driver : process
    variable frame_idx : integer := 0;
    variable word24    : std_logic_vector(23 downto 0);
  begin
    sdata_in_tb <= '0';
    wait until config_done_out_tb = '1';
    wait for 1 us;

    while not stop_stim loop
      if (frame_idx mod 2 = 0) then
        wait until falling_edge(lrclk_tb); -- Left channel
        if frame_idx = 0 then
          word24 := expected_vals(0);
        else
          word24 := expected_vals2(0);
        end if;
      else
        wait until rising_edge(lrclk_tb);  -- Right channel
        if frame_idx = 1 then
          word24 := expected_vals(1);
        else
          word24 := expected_vals2(1);
        end if;
      end if;

      -- 1 BCLK alignment delay after LRCLK edge, then shift MSB-first
      wait until falling_edge(bclk_tb);
      for bit_idx in 23 downto 0 loop
        sdata_in_tb <= word24(bit_idx);
        wait until falling_edge(bclk_tb);
      end loop;
      sdata_in_tb <= '0';

      frame_idx := frame_idx + 1;
    end loop;

    wait;
  end process;

  test_case : process
    variable t1, t2     : time;
    variable period_int : integer;
  begin
    sw_enable_tb <= '0'; -- Start in bypass/passthrough mode
    gain_tb      <= (others => '0');

    wait until config_done_out_tb = '1';
    wait for 1 us; -- Let internal logic settle

    simulation_start(pads("I2S RX DSP TX TEST"), 3074);

    -- 1. Test the BCLK Period (Expected ~325517 ps / 0x4F78D)
    wait until rising_edge(bclk_tb);
      t1 := now;
    wait until falling_edge(bclk_tb);
      t2 := now;
    period_int := 2 * (t2 - t1) / 1 ps;
    compare(
      pads("BCLK PERIOD"),
      x"0004F78C",
      x"0004F78E",
      std_logic_vector(to_unsigned(period_int, 32))
    );

    -- 2. Test the LRCLK Period
    wait until rising_edge(lrclk_tb);
      t1 := now;
    wait until falling_edge(lrclk_tb);
      t2 := now;
    period_int := 2 * (t2 - t1) / 1 ps;
    compare(
      pads("LRCLK PERIOD"),
      x"013DE340",
      x"013DE352",
      std_logic_vector(to_unsigned(period_int, 32))
    );
-- Wait until sdata_out_tb starts toggling, then align S0 to a Left channel edge
    wait until sdata_out_tb = '1';
    wait until falling_edge(lrclk_tb);

    -- First two active samples after sync (Left = x"FFFFFF", Right = x"5A5A5A")
    for sample_idx in 0 to 1 loop
      if (sample_idx mod 2 = 0) then
        -- Already aligned to falling_edge(lrclk_tb)
        null;
      else
        wait until rising_edge(lrclk_tb);  -- Right Channel Start
      end if;

      -- I2S Delay: Data starts 1 BCLK cycle (4 MCLKs) after LRCLK toggle
      for i in 0 to 3 loop
        wait until rising_edge(aud_mclk_tb);
      end loop;

      for bit_idx in 23 downto 0 loop
        t1 := now;

        for i in 0 to 1 loop
          wait until rising_edge(aud_mclk_tb);
        end loop;

        if (sample_idx mod 2 = 0) then
          compare(
            pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " DATA"),
            x"0000000" & ("000" & expected_vals2(0)(bit_idx)),
            x"0000000" & ("000" & expected_vals2(0)(bit_idx)),
            x"0000000" & ("000" & sdata_out_tb)
          );
        else
          compare(
            pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " DATA"),
            x"0000000" & ("000" & expected_vals2(1)(bit_idx)),
            x"0000000" & ("000" & expected_vals2(1)(bit_idx)),
            x"0000000" & ("000" & sdata_out_tb)
          );
        end if;

        for i in 0 to 1 loop
          wait until rising_edge(aud_mclk_tb);
        end loop;

        t2 := now;
        period_int := (t2 - t1) / 1 ps;

        compare(
          pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " PERIOD"),
          x"0004F78C",
          x"0004F78E",
          std_logic_vector(to_unsigned(period_int, 32))
        );
      end loop;
    end loop;

    -- Remaining 62 samples (S2..S63)
    for sample_idx in 2 to 63 loop
      if (sample_idx mod 2 = 0) then
        wait until falling_edge(lrclk_tb); -- Left Channel Start
      else
        wait until rising_edge(lrclk_tb);  -- Right Channel Start
      end if;

      for i in 0 to 3 loop
        wait until rising_edge(aud_mclk_tb);
      end loop;

      for bit_idx in 23 downto 0 loop
        t1 := now;

        for i in 0 to 1 loop
          wait until rising_edge(aud_mclk_tb);
        end loop;

        if (sample_idx mod 2 = 0) then
          compare(
            pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " DATA"),
            x"0000000" & ("000" & expected_vals2(0)(bit_idx)),
            x"0000000" & ("000" & expected_vals2(0)(bit_idx)),
            x"0000000" & ("000" & sdata_out_tb)
          );
        else
          compare(
            pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " DATA"),
            x"0000000" & ("000" & expected_vals2(1)(bit_idx)),
            x"0000000" & ("000" & expected_vals2(1)(bit_idx)),
            x"0000000" & ("000" & sdata_out_tb)
          );
        end if;

        for i in 0 to 1 loop
          wait until rising_edge(aud_mclk_tb);
        end loop;

        t2 := now;
        period_int := (t2 - t1) / 1 ps;

        compare(
          pads("S" & integer'image(sample_idx) & " B" & integer'image(bit_idx) & " PERIOD"),
          x"0004F78C",
          x"0004F78E",
          std_logic_vector(to_unsigned(period_int, 32))
        );
      end loop;
    end loop;

    stop_stim <= true;
    simulation_done(0);
    wait;

  end process;

end Behavioral;