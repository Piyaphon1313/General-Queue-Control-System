library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- BuzzerCtrl.vhd
-- Buzzer controller - Ding-Dong melody + Emergency alarm
--
-- Ding-Dong (triggered on queue call or recall):
--   DING : note E5  (659 Hz)  duration 200 ms
--   DONG : note C5  (523 Hz)  duration 300 ms
--   Total 500 ms, then silent.
--
-- Emergency mode:
--   Buzzer toggles at 4 Hz (ON/OFF) continuously.
--   Emergency overrides and cannot be muted.
--
-- Mute (SW14):
--   mute = '1' suppresses Ding-Dong only.
--   Emergency alarm always sounds regardless of mute.
--
-- Tone generation:
--   A square wave is produced by toggling tone_out every half-period.
--   DING half-period = 100 MHz / (659 * 2) = 75,873 clocks
--   DONG half-period = 100 MHz / (523 * 2) = 95,602 clocks
--
-- FSM states: IDLE -> DING_STATE -> DONG_STATE -> IDLE
--             Any state -> EMRG_STATE when emergency = '1'
-- ================================================================
entity BuzzerCtrl is
    Generic (
        CLK_FREQ_HZ : integer := 100_000_000
    );
    Port (
        clk        : in  STD_LOGIC;
        call_pulse : in  STD_LOGIC;   -- 1-clock pulse: trigger ding-dong
        emergency  : in  STD_LOGIC;   -- level HIGH: emergency mode
        mute       : in  STD_LOGIC;   -- level HIGH: mute ding-dong
        buzzer_out : out STD_LOGIC    -- to PMOD JA[0]
    );
end BuzzerCtrl;

architecture Behavioral of BuzzerCtrl is

    -- Tone half-periods (clock counts)
    constant DING_HALF : integer := 75_873;   -- E5 = 659 Hz
    constant DONG_HALF : integer := 95_602;   -- C5 = 523 Hz

    -- Note durations (clock counts)
    constant DING_DUR  : integer := 20_000_000;  -- 200 ms
    constant DONG_DUR  : integer := 30_000_000;  -- 300 ms

    -- Emergency blink half-period (4 Hz -> 125 ms per half)
    constant EMRG_HALF : integer := 12_500_000;

    -- FSM
    type state_t is (IDLE, DING_STATE, DONG_STATE, EMRG_STATE);
    signal state : state_t := IDLE;

    -- Counters
    signal dur_cnt  : integer range 0 to 30_000_000 := 0;  -- note/blink duration
    signal tone_cnt : integer range 0 to 95_602     := 0;  -- tone half-period
    signal tone_out : STD_LOGIC := '0';                    -- square wave output

begin

    process(clk)
    begin
        if rising_edge(clk) then
            case state is

                when IDLE =>
                    tone_out <= '0';
                    dur_cnt  <= 0;
                    tone_cnt <= 0;
                    if emergency = '1' then
                        state <= EMRG_STATE;
                    elsif call_pulse = '1' and mute = '0' then
                        state <= DING_STATE;
                    end if;

                -- DING: E5, 200 ms
                when DING_STATE =>
                    if emergency = '1' then
                        state    <= EMRG_STATE;
                        dur_cnt  <= 0;
                        tone_cnt <= 0;
                    elsif dur_cnt = DING_DUR then
                        state    <= DONG_STATE;
                        dur_cnt  <= 0;
                        tone_cnt <= 0;
                    else
                        dur_cnt <= dur_cnt + 1;
                        if tone_cnt = DING_HALF then
                            tone_cnt <= 0;
                            tone_out <= not tone_out;
                        else
                            tone_cnt <= tone_cnt + 1;
                        end if;
                    end if;

                -- DONG: C5, 300 ms
                when DONG_STATE =>
                    if emergency = '1' then
                        state    <= EMRG_STATE;
                        dur_cnt  <= 0;
                        tone_cnt <= 0;
                    elsif dur_cnt = DONG_DUR then
                        state    <= IDLE;
                        dur_cnt  <= 0;
                        tone_cnt <= 0;
                        tone_out <= '0';
                    else
                        dur_cnt <= dur_cnt + 1;
                        if tone_cnt = DONG_HALF then
                            tone_cnt <= 0;
                            tone_out <= not tone_out;
                        else
                            tone_cnt <= tone_cnt + 1;
                        end if;
                    end if;

                -- EMERGENCY: 4 Hz continuous blink, cannot be muted
                when EMRG_STATE =>
                    if emergency = '0' then
                        state    <= IDLE;
                        dur_cnt  <= 0;
                        tone_cnt <= 0;
                        tone_out <= '0';
                    else
                        if dur_cnt = EMRG_HALF then
                            dur_cnt  <= 0;
                            tone_out <= not tone_out;
                        else
                            dur_cnt <= dur_cnt + 1;
                        end if;
                    end if;

            end case;
        end if;
    end process;

    buzzer_out <= tone_out;

end Behavioral;
