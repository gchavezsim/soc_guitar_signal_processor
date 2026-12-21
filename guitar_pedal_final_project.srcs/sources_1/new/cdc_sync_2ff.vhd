library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity cdc_sync_2ff is
  generic (
    INIT_VAL : std_logic := '0'
  );
  port (
    dest_clk   : in  std_logic;
    dest_rst_n : in  std_logic; -- active-low reset in destination domain
    async_in   : in  std_logic;
    sync_out   : out std_logic
  );
end cdc_sync_2ff;

architecture rtl of cdc_sync_2ff is
  signal ff1 : std_logic := INIT_VAL;
  signal ff2 : std_logic := INIT_VAL;

  -- Helps Vivado recognize the CDC chain and place the FFs close together
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of ff1 : signal is "TRUE";
  attribute ASYNC_REG of ff2 : signal is "TRUE";
begin
  process(dest_clk)
  begin
    if rising_edge(dest_clk) then
      if dest_rst_n = '0' then
        ff1 <= INIT_VAL;
        ff2 <= INIT_VAL;
      else
        ff1 <= async_in;
        ff2 <= ff1;
      end if;
    end if;
  end process;

  sync_out <= ff2;
end rtl;