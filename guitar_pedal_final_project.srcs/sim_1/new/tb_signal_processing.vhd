library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_signal_processing is
end tb_signal_processing;

architecture sim of tb_signal_processing is

    -- DUT I/O
    signal sys_clk          : std_logic := '0';
    signal sys_resetn       : std_logic := '0';

    signal gain            : std_logic_vector(15 downto 0) := (others => '0');
    signal effect_enable   : std_logic := '0';

    signal m_axis_aud_tdata  : std_logic_vector(31 downto 0) := (others => '0');
    signal m_axis_aud_tid    : std_logic_vector(2 downto 0)  := "000";
    signal m_axis_aud_tvalid : std_logic := '0';
    signal m_axis_aud_tready : std_logic;

    signal s_axis_aud_tdata  : std_logic_vector(31 downto 0);
    signal s_axis_aud_tid    : std_logic_vector(2 downto 0);
    signal s_axis_aud_tvalid : std_logic;
    signal s_axis_aud_tready : std_logic := '1';
    signal input_audio  : signed(23 downto 0);
    signal output_audio : signed(23 downto 0);


    constant CLK_PERIOD : time := 10 ns;

begin

    -------------------------------------------------------------------------
    -- DUT
    -------------------------------------------------------------------------
    uut : entity work.signal_processing
    port map (
        sys_clk           => sys_clk,
        sys_resetn        => sys_resetn,

        gain             => gain,
        effect_enable    => effect_enable,

        m_axis_aud_tdata  => m_axis_aud_tdata,
        m_axis_aud_tid    => m_axis_aud_tid,
        m_axis_aud_tvalid => m_axis_aud_tvalid,
        m_axis_aud_tready => m_axis_aud_tready,

        s_axis_aud_tdata  => s_axis_aud_tdata,
        s_axis_aud_tid    => s_axis_aud_tid,
        s_axis_aud_tvalid => s_axis_aud_tvalid,
        s_axis_aud_tready => s_axis_aud_tready
    );

    -------------------------------------------------------------------------
    -- Clock
    -------------------------------------------------------------------------
    clk_proc : process
    begin
        while true loop
            sys_clk <= '0';
            wait for CLK_PERIOD/2;
            sys_clk <= '1';
            wait for CLK_PERIOD/2;
        end loop;
    end process;

    -------------------------------------------------------------------------
    -- Stimulus
    -------------------------------------------------------------------------
    stim_proc : process

        procedure send_triangle (
            constant gain_sel : std_logic_vector(15 downto 0);
            constant enable   : std_logic
        ) is
            constant MIN_VAL : integer := -2500000;
            constant MAX_VAL : integer :=  2500000;
            constant STEP    : integer :=  10000;
        
            variable sample    : integer := MIN_VAL;
            variable direction : integer := 1;
            variable audio24   : signed(23 downto 0);
        begin
        
            gain          <= gain_sel;
            effect_enable <= enable;
            m_axis_aud_tid <= "000";
            m_axis_aud_tvalid <= '1';
        
            -- 1200 samples = 2 full triangle periods
            for n in 0 to 1000 loop
        
                wait until rising_edge(sys_clk);
        
                if m_axis_aud_tready = '1' then
        
                    audio24 := to_signed(sample, 24);
        
                    m_axis_aud_tdata <=
                        "0000" &
                        std_logic_vector(audio24) &
                        "0000";
        
                    sample := sample + direction * STEP;
        
                    if sample >= MAX_VAL then
                        sample := MAX_VAL;
                        direction := -1;
        
                    elsif sample <= MIN_VAL then
                        sample := MIN_VAL;
                        direction := 1;
        
                    end if;
        
                end if;
        
            end loop;
        
            m_axis_aud_tvalid <= '0';
        
            wait for 100 ns;
        end procedure;
    begin

        ---------------------------------------------------------------------
        -- Reset
        ---------------------------------------------------------------------
        wait for 100 ns;
        sys_resetn <= '1';

        ---------------------------------------------------------------------
        -- TEST 1 : Passthrough
        ---------------------------------------------------------------------
        report "TEST 1: PASSTHROUGH";
        send_triangle(x"0000", '0');

        ---------------------------------------------------------------------
        -- TEST 2 : 2x Gain
        ---------------------------------------------------------------------
        report "TEST 2: 2X GAIN";
        send_triangle(x"0001", '1');

        ---------------------------------------------------------------------
        -- TEST 3 : 4x Gain
        ---------------------------------------------------------------------
        report "TEST 3: 4X GAIN";
        send_triangle(x"0002", '1');

        ---------------------------------------------------------------------
        -- TEST 4 : 8x Gain
        ---------------------------------------------------------------------
        report "TEST 4: 8X GAIN";
        send_triangle(x"0004", '1');

        wait;
    end process;
    
    input_audio  <= signed(m_axis_aud_tdata(27 downto 4));
    output_audio <= signed(s_axis_aud_tdata(27 downto 4));

end sim;