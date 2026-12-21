-------------------------------------------------------------------------------
-- Title      : CSUN ECE 520 / SoC System Top
-- Project    : Zybo Z7-10 SSM2603 + PS I2C + PL RX/DSP/TX
-------------------------------------------------------------------------------
-- File       : system_top.vhd
-- Author     : Gerardo Chavez <gchavezsim@gmail.com>
-- Company    : CSUN
-- Created    : 2026-12-06
-- Platform   : Vivado 2023.2 / Zybo Z7-10
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
library UNISIM;
use UNISIM.VComponents.all;

entity system_top is
  Port (
    -- Zybo Z7-10 PL Clock & Reset
    clk_in          : in    STD_LOGIC;
    reset           : in    STD_LOGIC;

    -- 4 Slide Switches: sw(0) = enable, sw(1) = 2x, sw(2) = 4x, sw(3) = 8x
    sw              : in    STD_LOGIC_VECTOR(3 downto 0);

    -- SSM2603 I2C Bus (via PS IIC_0 EMIO + IOBUF)
    ac_scl          : inout STD_LOGIC;
    ac_sda          : inout STD_LOGIC;

    -- SSM2603 I2S Audio Clocks, Mute & Data
    aud_mclk        : out   STD_LOGIC;
    bclk            : out   STD_LOGIC;
    lrclk           : out   STD_LOGIC;
    ac_reclrc       : out   STD_LOGIC;
    ac_muten        : out   STD_LOGIC;
    sdata_out       : out   STD_LOGIC;
    sdata_in        : in    STD_LOGIC;

    -- Status LEDs: led(0) = config_done_out, led(1) = irq
    config_done_out : out   STD_LOGIC;
    irq             : out   STD_LOGIC;

    -- Zynq PS Fixed IO & DDR
    DDR_addr        : inout STD_LOGIC_VECTOR(14 downto 0);
    DDR_ba          : inout STD_LOGIC_VECTOR(2 downto 0);
    DDR_cas_n       : inout STD_LOGIC;
    DDR_ck_n        : inout STD_LOGIC;
    DDR_ck_p        : inout STD_LOGIC;
    DDR_cke         : inout STD_LOGIC;
    DDR_cs_n        : inout STD_LOGIC;
    DDR_dm          : inout STD_LOGIC_VECTOR(3 downto 0);
    DDR_dq          : inout STD_LOGIC_VECTOR(31 downto 0);
    DDR_dqs_n       : inout STD_LOGIC_VECTOR(3 downto 0);
    DDR_dqs_p       : inout STD_LOGIC_VECTOR(3 downto 0);
    DDR_odt         : inout STD_LOGIC;
    DDR_ras_n       : inout STD_LOGIC;
    DDR_reset_n     : inout STD_LOGIC;
    DDR_we_n        : inout STD_LOGIC;
    FIXED_IO_ddr_vrn  : inout STD_LOGIC;
    FIXED_IO_ddr_vrp  : inout STD_LOGIC;
    FIXED_IO_mio      : inout STD_LOGIC_VECTOR(53 downto 0);
    FIXED_IO_ps_clk   : inout STD_LOGIC;
    FIXED_IO_ps_porb  : inout STD_LOGIC;
    FIXED_IO_ps_srstb : inout STD_LOGIC
  );
end system_top;

architecture Behavioral of system_top is
  component axi_guitar_pedal_wrapper is
    port (
      DDR_addr          : inout STD_LOGIC_VECTOR(14 downto 0);
      DDR_ba            : inout STD_LOGIC_VECTOR(2 downto 0);
      DDR_cas_n         : inout STD_LOGIC;
      DDR_ck_n          : inout STD_LOGIC;
      DDR_ck_p          : inout STD_LOGIC;
      DDR_cke           : inout STD_LOGIC;
      DDR_cs_n          : inout STD_LOGIC;
      DDR_dm            : inout STD_LOGIC_VECTOR(3 downto 0);
      DDR_dq            : inout STD_LOGIC_VECTOR(31 downto 0);
      DDR_dqs_n         : inout STD_LOGIC_VECTOR(3 downto 0);
      DDR_dqs_p         : inout STD_LOGIC_VECTOR(3 downto 0);
      DDR_odt           : inout STD_LOGIC;
      DDR_ras_n         : inout STD_LOGIC;
      DDR_reset_n       : inout STD_LOGIC;
      DDR_we_n          : inout STD_LOGIC;
      FIXED_IO_ddr_vrn  : inout STD_LOGIC;
      FIXED_IO_ddr_vrp  : inout STD_LOGIC;
      FIXED_IO_mio      : inout STD_LOGIC_VECTOR(53 downto 0);
      FIXED_IO_ps_clk   : inout STD_LOGIC;
      FIXED_IO_ps_porb  : inout STD_LOGIC;
      FIXED_IO_ps_srstb : inout STD_LOGIC;
      I2C0_SCL_I_0      : in    STD_LOGIC;
      I2C0_SCL_O_0      : out   STD_LOGIC;
      I2C0_SCL_T_0      : out   STD_LOGIC;
      I2C0_SDA_I_0      : in    STD_LOGIC;
      I2C0_SDA_O_0      : out   STD_LOGIC;
      I2C0_SDA_T_0      : out   STD_LOGIC;
      sws_4bits_tri_i   : in    STD_LOGIC_VECTOR(3 downto 0)
    );
  end component;

  signal i2c0_scl_i    : std_logic;
  signal i2c0_scl_o    : std_logic;
  signal i2c0_scl_t    : std_logic;
  signal i2c0_sda_i    : std_logic;
  signal i2c0_sda_o    : std_logic;
  signal i2c0_sda_t    : std_logic;

  signal sw_enable_sig : std_logic;
  signal gain_sig      : std_logic_vector(15 downto 0);
  signal lrclk_sig     : std_logic;
begin

  -- Switch decoding: sw(0) enables DSP; sw(3:1) select 8x / 4x / 2x gain
  sw_enable_sig <= sw(0);

  gain_sig <= x"0004" when sw(3) = '1' else
              x"0002" when sw(2) = '1' else
              x"0001" when sw(1) = '1' else
              (others => '0');

  -- SSM2603 ADC frame clock & active-low mute release
  lrclk     <= lrclk_sig;
  ac_reclrc <= lrclk_sig;
  ac_muten  <= '1';

  -- I2C tri-state buffers for SSM2603 SCL and SDA
  scl_iobuf : IOBUF
    port map (
      O  => i2c0_scl_i,
      IO => ac_scl,
      I  => i2c0_scl_o,
      T  => i2c0_scl_t
    );

  sda_iobuf : IOBUF
    port map (
      O  => i2c0_sda_i,
      IO => ac_sda,
      I  => i2c0_sda_o,
      T  => i2c0_sda_t
    );

  -- Zynq PS Block Design Wrapper
  ps_bd_inst : axi_guitar_pedal_wrapper
    port map (
      DDR_addr          => DDR_addr,
      DDR_ba            => DDR_ba,
      DDR_cas_n         => DDR_cas_n,
      DDR_ck_n          => DDR_ck_n,
      DDR_ck_p          => DDR_ck_p,
      DDR_cke           => DDR_cke,
      DDR_cs_n          => DDR_cs_n,
      DDR_dm            => DDR_dm,
      DDR_dq            => DDR_dq,
      DDR_dqs_n         => DDR_dqs_n,
      DDR_dqs_p         => DDR_dqs_p,
      DDR_odt           => DDR_odt,
      DDR_ras_n         => DDR_ras_n,
      DDR_reset_n       => DDR_reset_n,
      DDR_we_n          => DDR_we_n,
      FIXED_IO_ddr_vrn  => FIXED_IO_ddr_vrn,
      FIXED_IO_ddr_vrp  => FIXED_IO_ddr_vrp,
      FIXED_IO_mio      => FIXED_IO_mio,
      FIXED_IO_ps_clk   => FIXED_IO_ps_clk,
      FIXED_IO_ps_porb  => FIXED_IO_ps_porb,
      FIXED_IO_ps_srstb => FIXED_IO_ps_srstb,
      I2C0_SCL_I_0      => i2c0_scl_i,
      I2C0_SCL_O_0      => i2c0_scl_o,
      I2C0_SCL_T_0      => i2c0_scl_t,
      I2C0_SDA_I_0      => i2c0_sda_i,
      I2C0_SDA_O_0      => i2c0_sda_o,
      I2C0_SDA_T_0      => i2c0_sda_t,
      sws_4bits_tri_i   => sw
    );

  -- Existing PL RX -> DSP -> TX Datapath
  pl_top_inst : entity work.top
    port map (
      clk_in          => clk_in,
      reset           => reset,
      sw_enable       => sw_enable_sig,
      config_done_out => config_done_out,
      aud_mclk        => aud_mclk,
      bclk            => bclk,
      lrclk           => lrclk_sig,
      sdata_out       => sdata_out,
      sdata_in        => sdata_in,
      sys_clk_out     => open,
      wr_count        => open,
      rd_count        => open,
      irq             => irq,
      gain            => gain_sig
    );

end Behavioral;