----------------------------------------------------------------------------------
-- Company: 
-- Engineer: 
-- 
-- Create Date: 12/04/2026 01:32:41 PM
-- Design Name: 
-- Module Name: signal_processing - Behavioral
-- Project Name: 
-- Target Devices: 
-- Tool Versions: 
-- Description: 
-- 
-- Dependencies: 
-- 
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
-- 
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity signal_processing is
  Port (
    -- system control
    sys_clk            : in  STD_LOGIC;
    sys_resetn         : in  STD_LOGIC;
    
    -- control from PS
    gain               : in  STD_LOGIC_VECTOR(15 downto 0);
    effect_enable      : in  STD_LOGIC;
    
    -- AXI-Stream Master (input from I2S RX)
    m_axis_aud_tdata   : in  STD_LOGIC_VECTOR(31 downto 0);
    m_axis_aud_tid     : in  STD_LOGIC_VECTOR(2 downto 0);
    m_axis_aud_tvalid  : in  STD_LOGIC;
    m_axis_aud_tready  : out STD_LOGIC;
    
    -- AXI-Stream Slave (output to I2S TX)
    s_axis_aud_tdata   : out STD_LOGIC_VECTOR(31 downto 0);
    s_axis_aud_tid     : out STD_LOGIC_VECTOR(2 downto 0);
    s_axis_aud_tvalid  : out STD_LOGIC;
    s_axis_aud_tready  : in  STD_LOGIC   
  );
end signal_processing;

architecture Behavioral of signal_processing is
    constant MAX_24 : signed(26 downto 0) := to_signed( 8388607, 27); --  2^23 - 1
    constant MIN_24 : signed(26 downto 0) := to_signed(-8388608, 27); -- -2^23

    -- Stores the latest Left channel audio to mirror onto Right
    signal left_audio_hold : std_logic_vector(23 downto 0) := (others => '0');
begin
    --                     s_axis_aud tvalid = 0 -> dsp does not have data to send to i2s tx
    --                     s_axis_aud_tready = 1 -> tx is consuming data
    m_axis_aud_tready <= '1' when (s_axis_aud_tvalid = '0' or s_axis_aud_tready = '1') else '0';

    process(sys_clk)
        variable wide_sample : signed(26 downto 0);
        variable clamped_24  : signed(23 downto 0);
    begin
        if rising_edge(sys_clk) then
            if sys_resetn = '0' then
                s_axis_aud_tdata  <= (others => '0');
                s_axis_aud_tid    <= (others => '0');
                s_axis_aud_tvalid <= '0';
                left_audio_hold   <= (others => '0');
            else
                if m_axis_aud_tready = '1' then
                    s_axis_aud_tvalid <= m_axis_aud_tvalid;

                    if m_axis_aud_tvalid = '1' then
                        s_axis_aud_tid <= m_axis_aud_tid;

                        if m_axis_aud_tid = "000" then
                            -- IF LEFT CHANNEL: Process guitar input & save result
                            if effect_enable = '1' then
                                wide_sample := resize(signed(m_axis_aud_tdata(27 downto 4)), 27);

                                case gain(15 downto 0) is
                                    when x"0001" =>
                                        wide_sample := shift_left(wide_sample, 1); -- 2x gain
                                    when x"0002" =>
                                        wide_sample := shift_left(wide_sample, 2); -- 4x gain
                                    when x"0004" =>
                                        wide_sample := shift_left(wide_sample, 3); -- 8x gain
                                    when others =>
                                        wide_sample := (others => '0');
                                end case;

                                if wide_sample > MAX_24 then
                                    clamped_24 := resize(MAX_24, 24);
                                elsif wide_sample < MIN_24 then
                                    clamped_24 := resize(MIN_24, 24);
                                else
                                    clamped_24 := resize(wide_sample, 24);
                                end if;
                            else
                                clamped_24 := signed(m_axis_aud_tdata(27 downto 4)); -- bypass
                            end if;

                            left_audio_hold  <= std_logic_vector(clamped_24);
                            s_axis_aud_tdata <= m_axis_aud_tdata(31 downto 28) & std_logic_vector(clamped_24) & m_axis_aud_tdata(3 downto 0);
                        else
                            -- IF RIGHT CHANNEL ("001"): Mirror Left audio while keeping Right preamble/header
                            if effect_enable = '1' then
                                -- Mirror Left processed audio onto Right when effect is enabled
                                s_axis_aud_tdata <= m_axis_aud_tdata(31 downto 28) & left_audio_hold & m_axis_aud_tdata(3 downto 0);
                            else
                                -- True passthrough for Right channel when effect_enable = '0'
                                s_axis_aud_tdata <= m_axis_aud_tdata;
                            end if;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process;
end Behavioral;