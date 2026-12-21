-------------------------------------------------------------------------------
-- Title      : CSUN ECE 520 Final Project
-- Project    : I2S Transmitter & Receiver Implementation
-------------------------------------------------------------------------------
-- File       : top.vhd
-- Author     : Gerardo Chavez <gchavezsim@gmail.com>
-- Company    : CSUN
-- Created    : 2026-05-04
-- Last update: 2026-12-06
-- Platform   : Vivado 2023.2 / Zybo-Z710
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity top is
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
end top;

architecture Behavioral of top is
  COMPONENT i2s_receiver_0
    PORT (
      s_axi_ctrl_aclk     : IN  STD_LOGIC;
      s_axi_ctrl_aresetn  : IN  STD_LOGIC;
      aud_mclk            : IN  STD_LOGIC;
      aud_mrst            : IN  STD_LOGIC;
      m_axis_aud_aclk     : IN  STD_LOGIC;
      m_axis_aud_aresetn  : IN  STD_LOGIC;
      s_axi_ctrl_awvalid  : IN  STD_LOGIC;
      s_axi_ctrl_awready  : OUT STD_LOGIC;
      s_axi_ctrl_awaddr   : IN  STD_LOGIC_VECTOR(7 DOWNTO 0);
      s_axi_ctrl_wvalid   : IN  STD_LOGIC;
      s_axi_ctrl_wready   : OUT STD_LOGIC;
      s_axi_ctrl_wdata    : IN  STD_LOGIC_VECTOR(31 DOWNTO 0);
      s_axi_ctrl_bvalid   : OUT STD_LOGIC;
      s_axi_ctrl_bready   : IN  STD_LOGIC;
      s_axi_ctrl_bresp    : OUT STD_LOGIC_VECTOR(1 DOWNTO 0);
      s_axi_ctrl_arvalid  : IN  STD_LOGIC;
      s_axi_ctrl_arready  : OUT STD_LOGIC;
      s_axi_ctrl_araddr   : IN  STD_LOGIC_VECTOR(7 DOWNTO 0);
      s_axi_ctrl_rvalid   : OUT STD_LOGIC;
      s_axi_ctrl_rready   : IN  STD_LOGIC;
      s_axi_ctrl_rdata    : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
      s_axi_ctrl_rresp    : OUT STD_LOGIC_VECTOR(1 DOWNTO 0);
      irq                 : OUT STD_LOGIC;
      sdata_0_in          : IN  STD_LOGIC;
      m_axis_aud_tdata    : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
      m_axis_aud_tid      : OUT STD_LOGIC_VECTOR(2 DOWNTO 0);
      m_axis_aud_tvalid   : OUT STD_LOGIC;
      m_axis_aud_tready   : IN  STD_LOGIC
    );
  END COMPONENT;

  COMPONENT i2s_transmitter_0
    PORT (
      s_axi_ctrl_aclk    : IN  STD_LOGIC;
      s_axi_ctrl_aresetn : IN  STD_LOGIC;
      aud_mclk           : IN  STD_LOGIC;
      aud_mrst           : IN  STD_LOGIC;
      s_axis_aud_aclk    : IN  STD_LOGIC;
      s_axis_aud_aresetn : IN  STD_LOGIC;
      s_axi_ctrl_awvalid : IN  STD_LOGIC;
      s_axi_ctrl_awready : OUT STD_LOGIC;
      s_axi_ctrl_awaddr  : IN  STD_LOGIC_VECTOR(7 DOWNTO 0);
      s_axi_ctrl_wvalid  : IN  STD_LOGIC;
      s_axi_ctrl_wready  : OUT STD_LOGIC;
      s_axi_ctrl_wdata   : IN  STD_LOGIC_VECTOR(31 DOWNTO 0);
      s_axi_ctrl_bvalid  : OUT STD_LOGIC;
      s_axi_ctrl_bready  : IN  STD_LOGIC;
      s_axi_ctrl_bresp   : OUT STD_LOGIC_VECTOR(1 DOWNTO 0);
      s_axi_ctrl_arvalid : IN  STD_LOGIC;
      s_axi_ctrl_arready : OUT STD_LOGIC;
      s_axi_ctrl_araddr  : IN  STD_LOGIC_VECTOR(7 DOWNTO 0);
      s_axi_ctrl_rvalid  : OUT STD_LOGIC;
      s_axi_ctrl_rready  : IN  STD_LOGIC;
      s_axi_ctrl_rdata   : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
      s_axi_ctrl_rresp   : OUT STD_LOGIC_VECTOR(1 DOWNTO 0);
      irq                : OUT STD_LOGIC;
      lrclk_out          : OUT STD_LOGIC;
      sclk_out           : OUT STD_LOGIC;
      sdata_0_out        : OUT STD_LOGIC;
      s_axis_aud_tdata   : IN  STD_LOGIC_VECTOR(31 DOWNTO 0);
      s_axis_aud_tid     : IN  STD_LOGIC_VECTOR(2 DOWNTO 0);
      s_axis_aud_tvalid  : IN  STD_LOGIC;
      s_axis_aud_tready  : OUT STD_LOGIC;
      fifo_wrdata_count  : OUT STD_LOGIC_VECTOR(15 downto 0);
      fifo_rdata_count   : OUT STD_LOGIC_VECTOR(15 downto 0)
    );
  END COMPONENT;

  -- Clocks and Resets
  signal sys_clk         : std_logic;
  signal sys_resetn      : std_logic;
  signal sys_reset       : std_logic;
  signal sys_locked      : std_logic;
  signal audio_mclk      : std_logic;

  -- Synchronized resets and control in sys_clk (100 MHz) and audio_mclk (12.28814 MHz)
  signal sys_clk_resetn  : std_logic;
  signal aud_mclk_reset  : std_logic;
  signal sw_enable_sync  : std_logic;

  -- TX AXI-Lite Signals (Internal Interconnect)
  signal tx_axi_awaddr   : std_logic_vector(7 downto 0);
  signal tx_axi_awvalid  : std_logic;
  signal tx_axi_awready  : std_logic;
  signal tx_axi_wdata    : std_logic_vector(31 downto 0);
  signal tx_axi_wvalid   : std_logic;
  signal tx_axi_wready   : std_logic;
  signal tx_axi_bvalid   : std_logic;
  signal tx_axi_bready   : std_logic;
  signal tx_axi_araddr   : std_logic_vector(7 downto 0);
  signal tx_axi_arvalid  : std_logic;
  signal tx_axi_arready  : std_logic;
  signal tx_axi_rdata    : std_logic_vector(31 downto 0);
  signal tx_axi_rvalid   : std_logic;
  signal tx_axi_rready   : std_logic;

  -- RX AXI-Lite Signals (Internal Interconnect)
  signal rx_axi_awaddr   : std_logic_vector(7 downto 0);
  signal rx_axi_awvalid  : std_logic;
  signal rx_axi_awready  : std_logic;
  signal rx_axi_wdata    : std_logic_vector(31 downto 0);
  signal rx_axi_wvalid   : std_logic;
  signal rx_axi_wready   : std_logic;
  signal rx_axi_bvalid   : std_logic;
  signal rx_axi_bready   : std_logic;
  signal rx_axi_araddr   : std_logic_vector(7 downto 0);
  signal rx_axi_arvalid  : std_logic;
  signal rx_axi_arready  : std_logic;
  signal rx_axi_rdata    : std_logic_vector(31 downto 0);
  signal rx_axi_rvalid   : std_logic;
  signal rx_axi_rready   : std_logic;

  -- RX -> DSP AXI-Stream
  signal rx_axis_tdata   : std_logic_vector(31 downto 0);
  signal rx_axis_tid     : std_logic_vector(2 downto 0);
  signal rx_axis_tvalid  : std_logic;
  signal rx_axis_tready  : std_logic;

  -- DSP -> TX AXI-Stream
  signal tx_axis_tdata   : std_logic_vector(31 downto 0);
  signal tx_axis_tid     : std_logic_vector(2 downto 0);
  signal tx_axis_tvalid  : std_logic;
  signal tx_axis_tready  : std_logic;

  signal rx_irq          : std_logic;
  signal tx_irq          : std_logic;
  signal tx_config_done  : std_logic;
  signal rx_config_done  : std_logic;
  signal config_done     : std_logic;
begin

  -- 1. System Controller
  sys_con : entity work.system_controller
    port map (
      clk_in     => clk_in,
      reset_in   => reset,
      clk_out1   => sys_clk,
      clk_out2   => audio_mclk,
      locked     => sys_locked,
      resetn_out => sys_resetn,
      reset_out  => sys_reset
    );

  -- CDC 1a: Synchronize active-low reset into sys_clk domain (INIT_VAL='0' so safe at startup/reset)
  sync_rstn_sys_clk : entity work.cdc_sync_2ff
    generic map (
      INIT_VAL => '0'
    )
    port map (
      dest_clk   => sys_clk,
      dest_rst_n => '1',
      async_in   => sys_resetn,
      sync_out   => sys_clk_resetn
    );

  -- CDC 1b: Synchronize active-high audio reset into audio_mclk domain (INIT_VAL='1' so held in reset until released)
  sync_rst_aud_mclk : entity work.cdc_sync_2ff
    generic map (
      INIT_VAL => '1'
    )
    port map (
      dest_clk   => audio_mclk,
      dest_rst_n => '1',
      async_in   => sys_reset,
      sync_out   => aud_mclk_reset
    );

  -- CDC 1c: Synchronize single-bit effect enable into sys_clk domain
  sync_sw_enable : entity work.cdc_sync_2ff
    generic map (
      INIT_VAL => '0'
    )
    port map (
      dest_clk   => sys_clk,
      dest_rst_n => sys_clk_resetn,
      async_in   => sw_enable,
      sync_out   => sw_enable_sync
    );

  -- 2a. AXI State Machine for I2S TX
  inst_axi_tx : entity work.axi_sm
    port map (
      clk                => sys_clk,
      resetn             => sys_clk_resetn,
      enable             => sys_locked,
      config_finished    => tx_config_done,
      s_axi_ctrl_awaddr  => tx_axi_awaddr,
      s_axi_ctrl_awvalid => tx_axi_awvalid,
      s_axi_ctrl_awready => tx_axi_awready,
      s_axi_ctrl_wdata   => tx_axi_wdata,
      s_axi_ctrl_wvalid  => tx_axi_wvalid,
      s_axi_ctrl_wready  => tx_axi_wready,
      s_axi_ctrl_bvalid  => tx_axi_bvalid,
      s_axi_ctrl_bready  => tx_axi_bready,
      s_axi_ctrl_araddr  => tx_axi_araddr,
      s_axi_ctrl_arvalid => tx_axi_arvalid,
      s_axi_ctrl_arready => tx_axi_arready,
      s_axi_ctrl_rdata   => tx_axi_rdata,
      s_axi_ctrl_rvalid  => tx_axi_rvalid,
      s_axi_ctrl_rready  => tx_axi_rready
    );

  -- 2b. AXI State Machine for I2S RX
  inst_axi_rx : entity work.axi_sm
    port map (
      clk                => sys_clk,
      resetn             => sys_clk_resetn,
      enable             => sys_locked,
      config_finished    => rx_config_done,
      s_axi_ctrl_awaddr  => rx_axi_awaddr,
      s_axi_ctrl_awvalid => rx_axi_awvalid,
      s_axi_ctrl_awready => rx_axi_awready,
      s_axi_ctrl_wdata   => rx_axi_wdata,
      s_axi_ctrl_wvalid  => rx_axi_wvalid,
      s_axi_ctrl_wready  => rx_axi_wready,
      s_axi_ctrl_bvalid  => rx_axi_bvalid,
      s_axi_ctrl_bready  => rx_axi_bready,
      s_axi_ctrl_araddr  => rx_axi_araddr,
      s_axi_ctrl_arvalid => rx_axi_arvalid,
      s_axi_ctrl_arready => rx_axi_arready,
      s_axi_ctrl_rdata   => rx_axi_rdata,
      s_axi_ctrl_rvalid  => rx_axi_rvalid,
      s_axi_ctrl_rready  => rx_axi_rready
    );

  -- 3. I2S Receiver Instance
  i2s_rx_inst : i2s_receiver_0
    PORT MAP (
      s_axi_ctrl_aclk    => sys_clk,
      s_axi_ctrl_aresetn => sys_clk_resetn,
      aud_mclk           => audio_mclk,
      aud_mrst           => aud_mclk_reset,
      m_axis_aud_aclk    => sys_clk,
      m_axis_aud_aresetn => sys_clk_resetn,
      s_axi_ctrl_awvalid => rx_axi_awvalid,
      s_axi_ctrl_awready => rx_axi_awready,
      s_axi_ctrl_awaddr  => rx_axi_awaddr,
      s_axi_ctrl_wvalid  => rx_axi_wvalid,
      s_axi_ctrl_wready  => rx_axi_wready,
      s_axi_ctrl_wdata   => rx_axi_wdata,
      s_axi_ctrl_bvalid  => rx_axi_bvalid,
      s_axi_ctrl_bready  => rx_axi_bready,
      s_axi_ctrl_bresp   => open,
      s_axi_ctrl_arvalid => rx_axi_arvalid,
      s_axi_ctrl_arready => rx_axi_arready,
      s_axi_ctrl_araddr  => rx_axi_araddr,
      s_axi_ctrl_rvalid  => rx_axi_rvalid,
      s_axi_ctrl_rready  => rx_axi_rready,
      s_axi_ctrl_rdata   => rx_axi_rdata,
      s_axi_ctrl_rresp   => open,
      irq                => rx_irq,
      sdata_0_in         => sdata_in,
      m_axis_aud_tdata   => rx_axis_tdata,
      m_axis_aud_tid     => rx_axis_tid,
      m_axis_aud_tvalid  => rx_axis_tvalid,
      m_axis_aud_tready  => rx_axis_tready
    );

  -- 4. Signal Processing Block
  inst_signal_processing : entity work.signal_processing
    port map (
      sys_clk           => sys_clk,
      sys_resetn        => sys_clk_resetn,
      gain              => gain,
      effect_enable     => sw_enable_sync,
      m_axis_aud_tdata  => rx_axis_tdata,
      m_axis_aud_tid    => rx_axis_tid,
      m_axis_aud_tvalid => rx_axis_tvalid,
      m_axis_aud_tready => rx_axis_tready,
      s_axis_aud_tdata  => tx_axis_tdata,
      s_axis_aud_tid    => tx_axis_tid,
      s_axis_aud_tvalid => tx_axis_tvalid,
      s_axis_aud_tready => tx_axis_tready
    );

  -- 5. I2S Transmitter Instance
  i2s_tx_inst : i2s_transmitter_0
    PORT MAP (
      s_axi_ctrl_aclk    => sys_clk,
      s_axi_ctrl_aresetn => sys_clk_resetn,
      aud_mclk           => audio_mclk,
      aud_mrst           => aud_mclk_reset,
      s_axis_aud_aclk    => sys_clk,
      s_axis_aud_aresetn => sys_clk_resetn,
      s_axi_ctrl_awvalid => tx_axi_awvalid,
      s_axi_ctrl_awready => tx_axi_awready,
      s_axi_ctrl_awaddr  => tx_axi_awaddr,
      s_axi_ctrl_wvalid  => tx_axi_wvalid,
      s_axi_ctrl_wready  => tx_axi_wready,
      s_axi_ctrl_wdata   => tx_axi_wdata,
      s_axi_ctrl_bvalid  => tx_axi_bvalid,
      s_axi_ctrl_bready  => tx_axi_bready,
      s_axi_ctrl_bresp   => open,
      s_axi_ctrl_arvalid => tx_axi_arvalid,
      s_axi_ctrl_arready => tx_axi_arready,
      s_axi_ctrl_araddr  => tx_axi_araddr,
      s_axi_ctrl_rvalid  => tx_axi_rvalid,
      s_axi_ctrl_rready  => tx_axi_rready,
      s_axi_ctrl_rdata   => tx_axi_rdata,
      s_axi_ctrl_rresp   => open,
      s_axis_aud_tdata   => tx_axis_tdata,
      s_axis_aud_tid     => tx_axis_tid,
      s_axis_aud_tvalid  => tx_axis_tvalid,
      s_axis_aud_tready  => tx_axis_tready,
      irq                => tx_irq,
      lrclk_out          => lrclk,
      sclk_out           => bclk,
      sdata_0_out        => sdata_out,
      fifo_wrdata_count  => wr_count,
      fifo_rdata_count   => rd_count
    );

  config_done     <= tx_config_done and rx_config_done;
  irq             <= tx_irq or rx_irq;
  config_done_out <= config_done;
  aud_mclk        <= audio_mclk;
  sys_clk_out     <= sys_clk;

end Behavioral;