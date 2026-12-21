-------------------------------------------------------------------------------
-- Title      : CSUN ECE 420 Final Project
-- Project    : I2S Transmitter Implementation
-------------------------------------------------------------------------------
-- File       : axi_sm.vhd
-- Author     : Gerardo Chavez <gchavezsim@gmail.com>
-- Company    : CSUN
-- Created    : 2026-05-04
-- Last update: 2026-05-04
-- Platform   : Vivado / Modelsim
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
-- Description: AXI-Lite Master State Machine. Handles the sequential 
--              configuration of the I2S IP registers (Divider, Channels, 
--              IRQ, and Enable) via AXI write/read-verify transactions.
-------------------------------------------------------------------------------
-- Copyright (c) 2026 CSUN
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author      Description
-- 2026-05-04  1.0      gchavezsim  created
-------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity axi_sm is
  Port ( 
    -- System Inputs
    clk    : in STD_LOGIC;
    resetn : in STD_LOGIC; -- Assuming active-low from system_controller
    enable : in STD_LOGIC;
    
    -- Address Read Channel (AR)
    s_axi_ctrl_araddr  : out STD_LOGIC_VECTOR (7 downto 0);
    s_axi_ctrl_arvalid : out STD_LOGIC;
    s_axi_ctrl_arready : in  STD_LOGIC;
    
    -- Data Read Channel (R)
    s_axi_ctrl_rdata  : in  STD_LOGIC_VECTOR (31 downto 0);
    --s_axi_ctrl_rresp  : in  STD_LOGIC_VECTOR (1 downto 0);
    s_axi_ctrl_rvalid : in  STD_LOGIC;
    s_axi_ctrl_rready : out STD_LOGIC;
    
    -- Address Write Channel (AW)
    s_axi_ctrl_awaddr  : out STD_LOGIC_VECTOR (7 downto 0);
    s_axi_ctrl_awvalid : out STD_LOGIC;
    s_axi_ctrl_awready : in  STD_LOGIC;
    
    -- Data Write Channel (W)
    s_axi_ctrl_wdata  : out STD_LOGIC_VECTOR (31 downto 0);
    s_axi_ctrl_wvalid : out STD_LOGIC;
    s_axi_ctrl_wready : in  STD_LOGIC;  
    
    -- Write Response Channel (B)
    -- s_axi_ctrl_bresp  : in  STD_LOGIC_VECTOR(1 downto 0);
    s_axi_ctrl_bvalid : in  STD_LOGIC; 
    s_axi_ctrl_bready : out STD_LOGIC;
    
    config_finished : out STD_LOGIC
    
    -- rresp, rdata rresp is sent out by slave at the same time
    -- bresp and bvalid out sent out by slave at the same time
        -- both bresp and rresp senf out a 0b00 value when transaction is successful,
        -- all other values otherwise
  );
end axi_sm;
architecture Behavioral of axi_sm is
  -- State machine states declarations
  type state_type is (STATE_IDLE, STATE_AW_W, STATE_AW_W_WAIT, STATE_B, STATE_B_WAIT,
                      STATE_AR_R, STATE_AR_R_WAIT, STATE_COMP, STATE_SUCC, STATE_DONE);
  signal state      : state_type;
  signal next_state : state_type;
  
  -- asynch outputs
  signal s_axi_ctrl_araddr_r  : STD_LOGIC_VECTOR (7 downto 0);
  signal s_axi_ctrl_arvalid_r : STD_LOGIC;
  signal s_axi_ctrl_rready_r : STD_LOGIC;
  signal s_axi_ctrl_awaddr_r : STD_LOGIC_VECTOR (7 downto 0);
  signal s_axi_ctrl_awvalid_r : STD_LOGIC;
  signal s_axi_ctrl_wdata_r  : STD_LOGIC_VECTOR (31 downto 0);
  signal s_axi_ctrl_wvalid_r : STD_LOGIC;
  signal s_axi_ctrl_bready_r : STD_LOGIC;
  
  -- counter to write 3 AXI requests
  signal axi_req_cnt : unsigned(2 downto 0);
  signal aw_done : STD_LOGIC;
  signal w_done : STD_LOGIC;
  signal ar_done : STD_LOGIC;
  signal r_done : STD_LOGIC;
  
  type reg_entry is record
    addr : std_logic_vector(31 downto 0);
    data : std_logic_vector(31 downto 0);
  end record;
  
  type reg_array is array (0 to 3) of reg_entry;
  constant CONFIG_ROM : reg_array := (
      0 => (addr => x"00000020", data => x"00000002"), -- Divider
      1 => (addr => x"00000030", data => x"00000001"), -- Channels
      2 => (addr => x"00000010", data => x"8000000F"), -- irq enable
      3 => (addr => x"00000008", data => x"00000001")  -- Enable
  );
begin

  -----------------------------------------------------------------------------
  --
  -- Synchronous state changing logic
  --
  -----------------------------------------------------------------------------
  synch_state_process : process(clk) is
  begin
    if rising_edge(clk) then
      if resetn = '0' then
        state <= STATE_IDLE;            -- Our starting state
      else
        state <= next_state;            -- Synchronous update of state
      end if;
    end if;
  end process;

  -----------------------------------------------------------------------------
  --
  -- Asynchronous state logic
  --
  -----------------------------------------------------------------------------
  asynch_logic_process : process (all) is
  begin
    -- Default assignments to prevent latches
    next_state <= state;
    
    s_axi_ctrl_awaddr_r <= (others => '0');
    s_axi_ctrl_wdata_r <= (others => '0');
    s_axi_ctrl_awvalid_r <= '0';
    s_axi_ctrl_wvalid_r  <= '0';
    s_axi_ctrl_bready_r <= '0';
    s_axi_ctrl_araddr_r <= (others => '0');
    s_axi_ctrl_arvalid_r <= '0';
    s_axi_ctrl_rready_r <= '0';
    
    case (state) is
    
      when STATE_IDLE =>
        if enable = '1' then
          next_state <= STATE_AW_W;
        else 
          next_state <= STATE_IDLE;   
        end if; 
      
      when STATE_AW_W =>
        s_axi_ctrl_awaddr_r <= CONFIG_ROM(to_integer(axi_req_cnt)).addr(7 downto 0); 
        s_axi_ctrl_wdata_r  <= CONFIG_ROM(to_integer(axi_req_cnt)).data;
        
        s_axi_ctrl_awvalid_r <= '1';
        s_axi_ctrl_wvalid_r  <= '1';
        
        next_state <= STATE_AW_W_WAIT;
      
      when STATE_AW_W_WAIT =>      
        s_axi_ctrl_awaddr_r <= CONFIG_ROM(to_integer(axi_req_cnt)).addr(7 downto 0); 
        s_axi_ctrl_wdata_r  <= CONFIG_ROM(to_integer(axi_req_cnt)).data;
        
        s_axi_ctrl_awvalid_r <= NOT aw_done; 
        s_axi_ctrl_wvalid_r  <= NOT w_done;
        
        if aw_done = '1' and w_done = '1' then
          next_state <= STATE_B;
        else
          next_state <= STATE_AW_W_WAIT;
        end if;
      
      when STATE_B =>
        s_axi_ctrl_bready_r <= '1';
        
        next_state <= STATE_B_WAIT;
        
      when STATE_B_WAIT =>
        s_axi_ctrl_bready_r <= '1';
        if s_axi_ctrl_bvalid = '1' then
          next_state <= STATE_AR_R;
        else 
          next_state <= STATE_B_WAIT;
        end if;
      
      when STATE_AR_R =>
        s_axi_ctrl_araddr_r  <= CONFIG_ROM(to_integer(axi_req_cnt)).addr(7 downto 0);
        s_axi_ctrl_arvalid_r <= '1';
        s_axi_ctrl_rready_r  <= '1';
        next_state <= STATE_AR_R_WAIT;  
             
      when STATE_AR_R_WAIT =>
        s_axi_ctrl_araddr_r  <= CONFIG_ROM(to_integer(axi_req_cnt)).addr(7 downto 0);
        
        -- Drop valid as soon as ar_done is '1'
        s_axi_ctrl_arvalid_r <= NOT ar_done;
        s_axi_ctrl_rready_r <= '1';
        if ar_done = '1' and r_done = '1' then
          next_state <= STATE_COMP;
        else
          next_state <= STATE_AR_R_WAIT;
        end if;       
        
      when STATE_COMP =>
        if s_axi_ctrl_rdata = s_axi_ctrl_wdata then
          next_state <= STATE_SUCC;
        else
          next_state <= STATE_AW_W;
        end if;
      
      when STATE_SUCC =>
        if axi_req_cnt = x"3" then
          next_state <= STATE_DONE;
        else 
          next_state <= STATE_AW_W;
        end if;
        
      when STATE_DONE =>
        next_state <= STATE_DONE;
        
       when others =>
        next_state <= STATE_IDLE;
    end case;
  end process;
  
  
  -----------------------------------------------------------------------------
  synch_signals_process : process(clk) is
  begin
    if rising_edge(clk) then
      if resetn = '0' then
        axi_req_cnt <= (others => '0');
        aw_done <= '0';
        w_done  <= '0';
        ar_done <= '0';
        r_done  <= '0';
        s_axi_ctrl_araddr <= (others => '0');
        s_axi_ctrl_arvalid <= '0';
        s_axi_ctrl_rready <= '0';
        s_axi_ctrl_awaddr <= (others => '0');
        s_axi_ctrl_awvalid <= '0';
        s_axi_ctrl_wdata <= (others => '0');
        s_axi_ctrl_wvalid <= '0';
        s_axi_ctrl_bready <= '0';
        config_finished <= '0';
      else
        s_axi_ctrl_araddr <= s_axi_ctrl_araddr_r;
        s_axi_ctrl_arvalid <= s_axi_ctrl_arvalid_r;
        s_axi_ctrl_rready <= s_axi_ctrl_rready_r;
        s_axi_ctrl_awaddr <= s_axi_ctrl_awaddr_r;
        s_axi_ctrl_awvalid <= s_axi_ctrl_awvalid_r;
        s_axi_ctrl_wdata <= s_axi_ctrl_wdata_r;
        s_axi_ctrl_wvalid <= s_axi_ctrl_wvalid_r;
        s_axi_ctrl_bready <= s_axi_ctrl_bready_r;
        
        -- Latch handshakes
        if s_axi_ctrl_awvalid_r = '1' and s_axi_ctrl_awready = '1' then 
          aw_done <= '1';
        end if;
        if s_axi_ctrl_wvalid_r  = '1' and s_axi_ctrl_wready  = '1' then 
          w_done  <= '1';
        end if;
        if s_axi_ctrl_arvalid_r = '1' and s_axi_ctrl_arready = '1'then
          ar_done <= '1';
        end if;
        if s_axi_ctrl_rvalid = '1' then
          r_done <= '1';
        end if;

        -- Reset handshakes when moving to a new phase
        if state = STATE_B or state = STATE_IDLE then
          aw_done <= '0';
          w_done  <= '0';
        end if;
        
        if state = STATE_COMP or state = STATE_IDLE then
          ar_done <= '0';
          r_done  <= '0';
        end if;   
          
        -- increment counter
        if state = STATE_IDLE then
          axi_req_cnt <= (others => '0');
        elsif state = STATE_SUCC then
           axi_req_cnt <= axi_req_cnt + 1;
        end if;
          
        if state = STATE_IDLE then
          config_finished <= '0';
        elsif state = STATE_DONE then
          config_finished <= '1';
        end if;
      end if;       
    end if;
  end process; 
end Behavioral;
