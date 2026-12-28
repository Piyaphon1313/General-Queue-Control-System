library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- QueueSystem.vhd  (v5 - VIP + FIFO recall depth 5)
--
-- 7-Segment display (8 digits):
--   AN7-AN4 : "A xxx" = current ticket channel A  (000-999, 000=idle)
--   AN3-AN0 : "b xxx" = current ticket channel B
--   VIP mode: AN6 shows 'A' again -> "AA xx"
--             AN2 shows 'b' again -> "bb xx"
--
-- LED map (LD15-LD0):
--   LD15 = A: done      (current = 0, ready for next call)
--   LD14 = A: serving   (current != 0)
--   LD13 = A: VIP       (currently serving a VIP ticket)
--   LD12 = A: recall    (at least one ticket waiting in recall FIFO)
--   LD11 = A: no queue  (all A and VIP tickets called, recall empty)
--   LD10-LD8 = recall count A (3-bit binary, 0-5)
--   LD7  = B: done
--   LD6  = B: serving
--   LD5  = B: VIP
--   LD4  = B: recall
--   LD3  = B: no queue
--   LD2-LD1 = recall count B [2:1]
--   LD0  = take blink (flashes twice when a ticket is issued)
-- ================================================================

entity QueueSystem is
    Port (
        clk         : in  STD_LOGIC;
        sw_ab       : in  STD_LOGIC;   -- SW0: channel select for take/recall (0=A, 1=B)
        sw_vip      : in  STD_LOGIC;   -- SW2: VIP take mode
        resetcount  : in  STD_LOGIC;   -- synchronous reset (active HIGH)

        take_btn    : in  STD_LOGIC;   -- 1-clock pulse: issue ticket
        arriveA_btn : in  STD_LOGIC;   -- 1-clock pulse: call next for channel A
        arriveB_btn : in  STD_LOGIC;   -- 1-clock pulse: call next for channel B
        doneA_btn   : in  STD_LOGIC;   -- 1-clock pulse: finish serving channel A
        doneB_btn   : in  STD_LOGIC;   -- 1-clock pulse: finish serving channel B
        recallA_btn : in  STD_LOGIC;   -- 1-clock pulse: recall skipped ticket A
        recallB_btn : in  STD_LOGIC;   -- 1-clock pulse: recall skipped ticket B

        sw_show_queue  : in  STD_LOGIC;   -- SW3: display remaining queue count
        sw_show_recall : in  STD_LOGIC;   -- SW4: display recall count

        seg : out STD_LOGIC_VECTOR(6 downto 0);  -- 7-segment segments (active LOW)
        an  : out STD_LOGIC_VECTOR(7 downto 0);  -- digit anodes (active LOW)
        led : out STD_LOGIC_VECTOR(15 downto 0)
    );
end QueueSystem;

architecture Structural of QueueSystem is

    signal issuedA_s   : INTEGER range 0 to 999;
    signal issuedB_s   : INTEGER range 0 to 999;
    signal issuedVIP_s : INTEGER range 0 to 999;
    signal currentA_s  : INTEGER range 0 to 999;
    signal currentB_s  : INTEGER range 0 to 999;
    signal recallA_cnt : INTEGER range 0 to 5;
    signal recallB_cnt : INTEGER range 0 to 5;
    signal nextA_s     : INTEGER range 1 to 1000;
    signal nextB_s     : INTEGER range 1 to 1000;
    signal nextVIP_s   : INTEGER range 1 to 1000;
    signal is_vip_A_s  : STD_LOGIC;
    signal is_vip_B_s  : STD_LOGIC;

    -- 7-segment multiplexer
    signal refresh_cnt  : unsigned(19 downto 0) := (others => '0');
    signal active_digit : integer range 0 to 7  := 0;
    signal current_val  : integer range 0 to 15 := 15;

    -- Display mode (registered to detect which switch was toggled last)
    -- mode 0 = normal  1 = queue count  2 = recall count
    signal disp_mode      : integer range 0 to 2 := 0;
    signal sw_queue_d     : STD_LOGIC := '0';   -- delayed SW3
    signal sw_recall_d    : STD_LOGIC := '0';   -- delayed SW4

    -- Remaining queue counts
    signal remainA_s      : integer range 0 to 999 := 0;
    signal remainB_s      : integer range 0 to 999 := 0;

    -- LD0: take blink - flashes twice (100 ms ON / 100 ms OFF) on each ticket issue
    -- State machine: 0=idle, 1=ON1, 2=OFF1, 3=ON2, 4=OFF2
    constant BLINK_DUR    : integer := 10_000_000;  -- 100 ms at 100 MHz
    signal take_blink_cnt : integer range 0 to 10_000_000 := 0;
    signal take_blink_seq : integer range 0 to 4          := 0;
    signal take_blink_st  : STD_LOGIC := '0';


    component FunctionTake
        Port (
            clk        : in  STD_LOGIC;
            resetcount : in  STD_LOGIC;
            take_btn   : in  STD_LOGIC;
            sw_ab      : in  STD_LOGIC;
            sw_vip     : in  STD_LOGIC;
            issuedA    : out INTEGER range 0 to 999;
            issuedB    : out INTEGER range 0 to 999;
            issuedVIP  : out INTEGER range 0 to 999
        );
    end component;

    component FunctionArrive
        Port (
            clk           : in  STD_LOGIC;
            resetcount    : in  STD_LOGIC;
            issuedA       : in  INTEGER range 0 to 999;
            issuedB       : in  INTEGER range 0 to 999;
            issuedVIP     : in  INTEGER range 0 to 999;
            arriveA_btn   : in  STD_LOGIC;
            arriveB_btn   : in  STD_LOGIC;
            doneA_btn     : in  STD_LOGIC;
            doneB_btn     : in  STD_LOGIC;
            recallA_btn   : in  STD_LOGIC;
            recallB_btn   : in  STD_LOGIC;
            currentA_out  : out INTEGER range 0 to 999;
            currentB_out  : out INTEGER range 0 to 999;
            recallA_count : out INTEGER range 0 to 5;
            recallB_count : out INTEGER range 0 to 5;
            nextA_out     : out INTEGER range 1 to 1000;
            nextB_out     : out INTEGER range 1 to 1000;
            nextVIP_out   : out INTEGER range 1 to 1000;
            is_vip_A      : out STD_LOGIC;
            is_vip_B      : out STD_LOGIC
        );
    end component;

begin

    u_take: FunctionTake
        port map(
            clk        => clk,
            resetcount => resetcount,
            take_btn   => take_btn,
            sw_ab      => sw_ab,
            sw_vip     => sw_vip,
            issuedA    => issuedA_s,
            issuedB    => issuedB_s,
            issuedVIP  => issuedVIP_s
        );

    u_arrive: FunctionArrive
        port map(
            clk           => clk,
            resetcount    => resetcount,
            issuedA       => issuedA_s,
            issuedB       => issuedB_s,
            issuedVIP     => issuedVIP_s,
            arriveA_btn   => arriveA_btn,
            arriveB_btn   => arriveB_btn,
            doneA_btn     => doneA_btn,
            doneB_btn     => doneB_btn,
            recallA_btn   => recallA_btn,
            recallB_btn   => recallB_btn,
            currentA_out  => currentA_s,
            currentB_out  => currentB_s,
            recallA_count => recallA_cnt,
            recallB_count => recallB_cnt,
            nextA_out     => nextA_s,
            nextB_out     => nextB_s,
            nextVIP_out   => nextVIP_s,
            is_vip_A      => is_vip_A_s,
            is_vip_B      => is_vip_B_s
        );

    -- ----------------------------------------------------------------
    -- LED assignments  (each bit has exactly one driver)
    --
    -- LD15 = A: done        (current = 0, ready for next call)
    -- LD14 = A: serving     (current != 0)
    -- LD13 = A: VIP waiting (nextVIP <= issuedVIP, i.e. VIP tickets still queued)
    -- LD12 = A: recall      (at least one ticket in recall FIFO)
    -- LD11 = A: no queue    (all tickets called, recall empty)
    -- LD10-LD8 = '0'        (unused)
    -- LD7  = B: done
    -- LD6  = B: serving
    -- LD5  = B: VIP waiting
    -- LD4  = B: recall
    -- LD3  = B: no queue
    -- LD2-LD1 = '0'         (unused)
    -- LD0  = take blink     (flashes twice on ticket issue)
    -- ----------------------------------------------------------------

    -- Channel A (LD15-LD8)
    led(15) <= '1' when currentA_s = 0 else '0';              -- done / idle
    led(14) <= '1' when currentA_s /= 0 else '0';             -- serving
    led(13) <= '1' when nextVIP_s <= issuedVIP_s else '0';    -- VIP tickets waiting in queue
    led(12) <= '1' when recallA_cnt > 0 else '0';             -- recall pending
    led(11) <= '1' when nextA_s > issuedA_s                   -- no queue remaining
                        and nextVIP_s > issuedVIP_s
                        and recallA_cnt = 0 else '0';
    led(10 downto 8) <= "000";                                 -- unused

    -- Channel B (LD7-LD0)
    led(7) <= '1' when currentB_s = 0 else '0';
    led(6) <= '1' when currentB_s /= 0 else '0';
    led(5) <= '1' when nextVIP_s <= issuedVIP_s else '0';     -- VIP tickets waiting in queue
    led(4) <= '1' when recallB_cnt > 0 else '0';
    led(3) <= '1' when nextB_s > issuedB_s
                       and nextVIP_s > issuedVIP_s
                       and recallB_cnt = 0 else '0';
    led(2 downto 1) <= "00";                                   -- unused
    led(0)          <= take_blink_st;                          -- take blink (single driver)

    -- ----------------------------------------------------------------
    -- Take blink: LD0 flashes twice when a ticket is issued
    -- Sequence: idle(0) -> ON(1) -> OFF(2) -> ON(3) -> OFF(4) -> idle
    -- ----------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if resetcount = '1' then
                take_blink_cnt <= 0;
                take_blink_seq <= 0;
                take_blink_st  <= '0';
            elsif take_btn = '1' and take_blink_seq = 0 then
                take_blink_seq <= 1;
                take_blink_cnt <= 0;
                take_blink_st  <= '1';
            elsif take_blink_seq > 0 then
                if take_blink_cnt = BLINK_DUR then
                    take_blink_cnt <= 0;
                    if take_blink_seq = 4 then
                        take_blink_seq <= 0;
                        take_blink_st  <= '0';
                    else
                        take_blink_seq <= take_blink_seq + 1;
                        take_blink_st  <= not take_blink_st;
                    end if;
                else
                    take_blink_cnt <= take_blink_cnt + 1;
                end if;
            end if;
        end if;
    end process;

    -- ----------------------------------------------------------------
    -- Remaining queue count (tickets issued but not yet called)
    -- remainA = max(0, issuedA - nextA + 1)
    -- ----------------------------------------------------------------
    -- Tickets called so far = nextX - 1 (nextX starts at 1)
    -- Remaining = issued - called = issuedX - (nextX - 1) = issuedX - nextX + 1
    remainA_s <= (issuedA_s - nextA_s + 1) when issuedA_s >= (nextA_s - 1) else 0;
    remainB_s <= (issuedB_s - nextB_s + 1) when issuedB_s >= (nextB_s - 1) else 0;

    -- ----------------------------------------------------------------
    -- Display mode FSM
    -- Detects which SW was toggled last using rising-edge detection.
    -- Priority when both ON simultaneously: last toggled wins.
    -- Both OFF -> return to normal mode.
    -- ----------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            if resetcount = '1' then
                disp_mode   <= 0;
                sw_queue_d  <= '0';
                sw_recall_d <= '0';
            else
                sw_queue_d  <= sw_show_queue;
                sw_recall_d <= sw_show_recall;

                if sw_show_queue = '0' and sw_show_recall = '0' then
                    disp_mode <= 0;                      -- both off -> normal
                elsif sw_show_queue = '1' and sw_show_recall = '0' then
                    disp_mode <= 1;                      -- only queue count
                elsif sw_show_queue = '0' and sw_show_recall = '1' then
                    disp_mode <= 2;                      -- only recall count
                else
                    -- both on: whichever rose last wins
                    if sw_show_queue = '1' and sw_queue_d = '0' then
                        disp_mode <= 1;                  -- SW3 just turned on
                    elsif sw_show_recall = '1' and sw_recall_d = '0' then
                        disp_mode <= 2;                  -- SW4 just turned on
                    end if;
                    -- else: no new edge, keep current mode
                end if;
            end if;
        end if;
    end process;

    -- ----------------------------------------------------------------
    -- 7-Segment refresh counter (~100 Hz multiplex rate)
    -- ----------------------------------------------------------------
    process(clk)
    begin
        if rising_edge(clk) then
            refresh_cnt <= refresh_cnt + 1;
        end if;
    end process;

    active_digit <= to_integer(refresh_cnt(19 downto 17));

    -- ----------------------------------------------------------------
    -- Digit decode  (three display modes)
    --
    -- mode 0 - Normal / VIP:
    --   AN7='A'  AN6=H/A(vip)  AN5=T  AN4=U  |  AN3='b'  AN2=H/b(vip)  AN1=T  AN0=U
    --   e.g.  A 123  /  AA 03  |  b 056  /  bb 07
    --
    -- mode 1 - Remaining queue count:
    --   AN7='A'  AN6='='  AN5=tens  AN4=units  |  AN3='b'  AN2='='  AN1=tens  AN0=units
    --   e.g.  A=05  |  b=12
    --   Value = tickets issued minus tickets already called (0 when all called)
    --
    -- mode 2 - Recall count:
    --   AN7='A'  AN6='_'  AN5=blank  AN4=units  |  AN3='b'  AN2='_'  AN1=blank  AN0=units
    --   e.g.  A_3  |  b_1   (max recall depth = 5)
    --
    -- Segment codes:
    --   10='A'  11='b'  12='='  13='_' (bottom segment only)
    -- ----------------------------------------------------------------
    process(active_digit, currentA_s, currentB_s, is_vip_A_s, is_vip_B_s,
            disp_mode, remainA_s, remainB_s, recallA_cnt, recallB_cnt)
        variable vA : integer range 0 to 9;
        variable vB : integer range 0 to 9;
    begin
        current_val <= 15; -- default: blank

        case disp_mode is

            -- ---- Mode 0: normal current-ticket display ----
            when 0 =>
                case active_digit is
                    when 7 => current_val <= 10;
                    when 6 =>
                        if is_vip_A_s = '1' then current_val <= 10;
                        else vA := (currentA_s / 100) mod 10; current_val <= vA; end if;
                    when 5 => vA := (currentA_s / 10) mod 10; current_val <= vA;
                    when 4 => vA :=  currentA_s        mod 10; current_val <= vA;
                    when 3 => current_val <= 11;
                    when 2 =>
                        if is_vip_B_s = '1' then current_val <= 11;
                        else vB := (currentB_s / 100) mod 10; current_val <= vB; end if;
                    when 1 => vB := (currentB_s / 10) mod 10; current_val <= vB;
                    when 0 => vB :=  currentB_s        mod 10; current_val <= vB;
                    when others => current_val <= 15;
                end case;

            -- ---- Mode 1: remaining queue count  "A=xx | b=xx" ----
            when 1 =>
                case active_digit is
                    when 7 => current_val <= 10;                           -- 'A'
                    when 6 => current_val <= 12;                           -- '='
                    when 5 => vA := (remainA_s / 10) mod 10; current_val <= vA;
                    when 4 => vA :=  remainA_s        mod 10; current_val <= vA;
                    when 3 => current_val <= 11;                           -- 'b'
                    when 2 => current_val <= 12;                           -- '='
                    when 1 => vB := (remainB_s / 10) mod 10; current_val <= vB;
                    when 0 => vB :=  remainB_s        mod 10; current_val <= vB;
                    when others => current_val <= 15;
                end case;

            -- ---- Mode 2: recall count  "A_x | b_x" ----
            when 2 =>
                case active_digit is
                    when 7 => current_val <= 10;                           -- 'A'
                    when 6 => current_val <= 13;                           -- '_'
                    when 5 => current_val <= 15;                           -- blank
                    when 4 => current_val <= recallA_cnt;                  -- 0-5
                    when 3 => current_val <= 11;                           -- 'b'
                    when 2 => current_val <= 13;                           -- '_'
                    when 1 => current_val <= 15;                           -- blank
                    when 0 => current_val <= recallB_cnt;                  -- 0-5
                    when others => current_val <= 15;
                end case;

            when others => current_val <= 15;
        end case;
    end process;

    -- Anode select
    process(active_digit)
    begin
        an <= (others => '1');
        an(active_digit) <= '0';
    end process;

    -- Segment decode (active LOW, gfedcba order)
    process(current_val)
    begin
        case current_val is
            when 0      => seg <= "1000000";
            when 1      => seg <= "1111001";
            when 2      => seg <= "0100100";
            when 3      => seg <= "0110000";
            when 4      => seg <= "0011001";
            when 5      => seg <= "0010010";
            when 6      => seg <= "0000010";
            when 7      => seg <= "1111000";
            when 8      => seg <= "0000000";
            when 9      => seg <= "0010000";
            when 10     => seg <= "0001000";  -- A
            when 11     => seg <= "0000011";  -- b
            when 12     => seg <= "0110110";  -- = (segments g+d: middle+bottom bar)
            when 13     => seg <= "1110111";  -- _ (segment d only: bottom bar)
            when others => seg <= "1111111";  -- blank
        end case;
    end process;

end Structural;
