library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- FunctionTake.vhd  (v2 - VIP support)
--
-- Ticket issuance logic:
--   sw_vip = '1'              -> issue VIP ticket (sw_ab ignored)
--   sw_vip = '0', sw_ab = '0' -> issue channel A ticket
--   sw_vip = '0', sw_ab = '1' -> issue channel B ticket
--
-- Counters saturate at 999 and do not wrap.
-- All counters reset to 0 when resetcount = '1'.
-- ================================================================
entity FunctionTake is
    Port (
        clk        : in  STD_LOGIC;
        resetcount : in  STD_LOGIC;   -- synchronous reset (active HIGH)
        take_btn   : in  STD_LOGIC;   -- 1-clock pulse from debouncer
        sw_ab      : in  STD_LOGIC;   -- SW0: channel select (0=A, 1=B)
        sw_vip     : in  STD_LOGIC;   -- SW2: VIP mode
        issuedA    : out INTEGER range 0 to 999;
        issuedB    : out INTEGER range 0 to 999;
        issuedVIP  : out INTEGER range 0 to 999
    );
end FunctionTake;

architecture Behavioral of FunctionTake is
    signal A_count   : INTEGER range 0 to 999 := 0;
    signal B_count   : INTEGER range 0 to 999 := 0;
    signal VIP_count : INTEGER range 0 to 999 := 0;
begin
    process(clk)
    begin
        if rising_edge(clk) then
            if resetcount = '1' then
                A_count <= 0;  B_count <= 0;  VIP_count <= 0;
            elsif take_btn = '1' then
                if sw_vip = '1' then
                    if VIP_count < 999 then VIP_count <= VIP_count + 1; end if;
                elsif sw_ab = '0' then
                    if A_count   < 999 then A_count   <= A_count   + 1; end if;
                else
                    if B_count   < 999 then B_count   <= B_count   + 1; end if;
                end if;
            end if;
        end if;
    end process;

    issuedA   <= A_count;
    issuedB   <= B_count;
    issuedVIP <= VIP_count;
end Behavioral;
