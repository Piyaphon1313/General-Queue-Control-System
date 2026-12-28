library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- Debounce.vhd
-- Hardware button debouncer with one-pulse output
--
-- Operation:
--   1. Input is first synchronized through a 2-FF chain to prevent
--      metastability.
--   2. A counter runs while the synchronized input differs from the
--      last stable level. When the counter reaches MAX_CNT the new
--      level is accepted as stable.
--   3. A rising-edge detector on the stable signal produces a single
--      clock-cycle pulse (btn_pulse) on each confirmed button press.
--
-- Default parameters: 100 MHz clock, 20 ms debounce window
--   MAX_CNT = (100_000_000 / 1000) * 20 = 2_000_000 clocks
-- ================================================================
entity Debounce is
    Generic (
        CLK_FREQ_HZ : integer := 100_000_000;
        DEBOUNCE_MS : integer := 20
    );
    Port (
        clk       : in  STD_LOGIC;
        btn_in    : in  STD_LOGIC;   -- raw button input (active HIGH)
        btn_pulse : out STD_LOGIC    -- 1-clock pulse on confirmed press
    );
end Debounce;

architecture Behavioral of Debounce is
    constant MAX_CNT : integer := (CLK_FREQ_HZ / 1000) * DEBOUNCE_MS;

    signal sync    : STD_LOGIC_VECTOR(1 downto 0) := "00"; -- 2-FF synchronizer
    signal counter : integer range 0 to MAX_CNT := 0;
    signal stable  : STD_LOGIC := '0';  -- debounced level
    signal prev    : STD_LOGIC := '0';  -- previous stable level for edge detect
begin

    process(clk)
    begin
        if rising_edge(clk) then
            -- Stage 1: synchronize raw input
            sync <= sync(0) & btn_in;

            -- Stage 2: debounce - require stable input for MAX_CNT cycles
            if sync(1) /= stable then
                if counter = MAX_CNT then
                    stable  <= sync(1);
                    counter <= 0;
                else
                    counter <= counter + 1;
                end if;
            else
                counter <= 0;
            end if;

            -- Stage 3: generate one-clock pulse on rising edge of stable
            prev <= stable;
            if stable = '1' and prev = '0' then
                btn_pulse <= '1';
            else
                btn_pulse <= '0';
            end if;
        end if;
    end process;

end Behavioral;
