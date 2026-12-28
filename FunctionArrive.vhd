library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- FunctionArrive.vhd  (v5 - VIP priority + FIFO recall depth 5)
--
-- All channels (A and B) are handled in a single process so that
-- the shared nextVIP counter has exactly one driver, avoiding
-- multi-driven net errors.
--
-- Priority per channel: ARRIVE > RECALL > DONE
--   Using elsif chain ensures no last-assignment ambiguity.
--
-- VIP priority:
--   arriveA -> call VIP first if available, else call next A
--   arriveB -> call VIP first if available, else call next B
--   nextVIP is shared: A and B will never serve the same VIP ticket.
--   If A and B both press arrive in the same clock cycle, A gets
--   the VIP and B sees the updated nextVIP on the next cycle.
--
-- SKIP / RECALL (circular FIFO, depth 5 per channel):
--   arrive while current != 0  -> push current + vip_flag into FIFO,
--                                  then call next ticket
--   recall while current  = 0  -> pop FIFO head; restores vip_flag
--   done                        -> clear current, clear vip_flag
--   FIFO full on new skip       -> oldest entry is dropped (head advances)
--
-- is_vip_A / is_vip_B:
--   '1' while the currently served ticket is a VIP ticket.
--   Used by QueueSystem to display "AA xx" / "bb xx" on 7-seg.
-- ================================================================

entity FunctionArrive is
    Port (
        clk          : in  STD_LOGIC;
        resetcount   : in  STD_LOGIC;   -- synchronous reset (active HIGH)

        issuedA      : in  INTEGER range 0 to 999;
        issuedB      : in  INTEGER range 0 to 999;
        issuedVIP    : in  INTEGER range 0 to 999;

        arriveA_btn  : in  STD_LOGIC;   -- 1-clock pulse: call next for channel A
        arriveB_btn  : in  STD_LOGIC;   -- 1-clock pulse: call next for channel B
        doneA_btn    : in  STD_LOGIC;   -- 1-clock pulse: finish serving channel A
        doneB_btn    : in  STD_LOGIC;   -- 1-clock pulse: finish serving channel B
        recallA_btn  : in  STD_LOGIC;   -- 1-clock pulse: recall skipped ticket (A)
        recallB_btn  : in  STD_LOGIC;   -- 1-clock pulse: recall skipped ticket (B)

        currentA_out  : out INTEGER range 0 to 999;
        currentB_out  : out INTEGER range 0 to 999;
        recallA_count : out INTEGER range 0 to 5;   -- number of tickets in recall FIFO A
        recallB_count : out INTEGER range 0 to 5;
        nextA_out     : out INTEGER range 1 to 1000; -- next ticket number to be called (A)
        nextB_out     : out INTEGER range 1 to 1000;
        nextVIP_out   : out INTEGER range 1 to 1000;
        is_vip_A      : out STD_LOGIC;  -- '1' when current A ticket is VIP
        is_vip_B      : out STD_LOGIC
    );
end FunctionArrive;

architecture Behavioral of FunctionArrive is

    constant FIFO_DEPTH : integer := 5;
    type fifo_t     is array(0 to FIFO_DEPTH - 1) of INTEGER range 0 to 999;
    type fifo_vip_t is array(0 to FIFO_DEPTH - 1) of STD_LOGIC;

    -- Shared VIP counter (single driver - must stay in one process)
    signal nextVIP   : INTEGER range 1 to 1000 := 1;

    -- Channel A
    signal nextA      : INTEGER range 1 to 1000 := 1;
    signal currentA   : INTEGER range 0 to 999  := 0;
    signal fifoA      : fifo_t     := (others => 0);
    signal fifoA_vip  : fifo_vip_t := (others => '0'); -- VIP flag stored alongside ticket number
    signal headA      : INTEGER range 0 to FIFO_DEPTH - 1 := 0;
    signal tailA      : INTEGER range 0 to FIFO_DEPTH - 1 := 0;
    signal countA     : INTEGER range 0 to FIFO_DEPTH     := 0;
    signal vip_A      : STD_LOGIC := '0';

    -- Channel B
    signal nextB      : INTEGER range 1 to 1000 := 1;
    signal currentB   : INTEGER range 0 to 999  := 0;
    signal fifoB      : fifo_t     := (others => 0);
    signal fifoB_vip  : fifo_vip_t := (others => '0');
    signal headB      : INTEGER range 0 to FIFO_DEPTH - 1 := 0;
    signal tailB      : INTEGER range 0 to FIFO_DEPTH - 1 := 0;
    signal countB     : INTEGER range 0 to FIFO_DEPTH     := 0;
    signal vip_B      : STD_LOGIC := '0';

begin

    -- ============================================================
    -- Single process for both channels + shared VIP counter
    -- ============================================================
    process(clk)
        variable fifo_a_dup : boolean;
        variable fifo_b_dup : boolean;
    begin
        if rising_edge(clk) then
            if resetcount = '1' then
                nextVIP   <= 1;
                nextA     <= 1;
                currentA  <= 0;
                fifoA     <= (others => 0);
                fifoA_vip <= (others => '0');
                headA     <= 0;  tailA <= 0;  countA <= 0;
                vip_A     <= '0';
                nextB     <= 1;
                currentB  <= 0;
                fifoB     <= (others => 0);
                fifoB_vip <= (others => '0');
                headB     <= 0;  tailB <= 0;  countB <= 0;
                vip_B     <= '0';

            else
                -- --------------------------------------------------
                -- Channel A  (priority: ARRIVE > RECALL > DONE)
                -- --------------------------------------------------
                if arriveA_btn = '1' then
                    -- Skip: push current into recall FIFO only if not already present
                    if currentA /= 0 then
                        -- Duplicate check: scan only occupied FIFO slots (head to head+count)
                        fifo_a_dup := false;
                        for i in 0 to FIFO_DEPTH - 1 loop
                            if i < countA then
                                if fifoA((headA + i) mod FIFO_DEPTH) = currentA and
                                   fifoA_vip((headA + i) mod FIFO_DEPTH) = vip_A then
                                    fifo_a_dup := true;
                                end if;
                            end if;
                        end loop;
                        if not fifo_a_dup then
                            fifoA(tailA)     <= currentA;
                            fifoA_vip(tailA) <= vip_A;
                            tailA            <= (tailA + 1) mod FIFO_DEPTH;
                            if countA < FIFO_DEPTH then
                                countA <= countA + 1;
                            else
                                headA <= (headA + 1) mod FIFO_DEPTH; -- drop oldest
                            end if;
                        end if;
                    end if;
                    -- Call next ticket (VIP has priority)
                    -- If no next ticket available: set current to 0 -> display A 000
                    if nextVIP <= issuedVIP then
                        currentA <= nextVIP;
                        nextVIP  <= nextVIP + 1;
                        vip_A    <= '1';
                    elsif nextA <= issuedA then
                        currentA <= nextA;
                        nextA    <= nextA + 1;
                        vip_A    <= '0';
                    else
                        currentA <= 0;  -- no more tickets -> show A 000
                        vip_A    <= '0';
                    end if;

                elsif recallA_btn = '1' and countA > 0 and currentA = 0 then
                    -- Recall: pop FIFO head and restore vip flag
                    currentA          <= fifoA(headA);
                    vip_A             <= fifoA_vip(headA);
                    fifoA(headA)      <= 0;
                    fifoA_vip(headA)  <= '0';
                    headA             <= (headA + 1) mod FIFO_DEPTH;
                    countA            <= countA - 1;

                elsif doneA_btn = '1' then
                    -- Done: clear current ticket
                    currentA <= 0;
                    vip_A    <= '0';
                end if;

                -- --------------------------------------------------
                -- Channel B  (priority: ARRIVE > RECALL > DONE)
                -- Note: if A already incremented nextVIP this cycle,
                --       B will see the updated value (safe, no double-call).
                -- --------------------------------------------------
                if arriveB_btn = '1' then
                    if currentB /= 0 then
                        fifo_b_dup := false;
                        for i in 0 to FIFO_DEPTH - 1 loop
                            if i < countB then
                                if fifoB((headB + i) mod FIFO_DEPTH) = currentB and
                                   fifoB_vip((headB + i) mod FIFO_DEPTH) = vip_B then
                                    fifo_b_dup := true;
                                end if;
                            end if;
                        end loop;
                        if not fifo_b_dup then
                            fifoB(tailB)     <= currentB;
                            fifoB_vip(tailB) <= vip_B;
                            tailB            <= (tailB + 1) mod FIFO_DEPTH;
                            if countB < FIFO_DEPTH then
                                countB <= countB + 1;
                            else
                                headB <= (headB + 1) mod FIFO_DEPTH;
                            end if;
                        end if;
                    end if;
                    if nextVIP <= issuedVIP then
                        currentB <= nextVIP;
                        nextVIP  <= nextVIP + 1;
                        vip_B    <= '1';
                    elsif nextB <= issuedB then
                        currentB <= nextB;
                        nextB    <= nextB + 1;
                        vip_B    <= '0';
                    else
                        currentB <= 0;  -- no more tickets -> show b 000
                        vip_B    <= '0';
                    end if;

                elsif recallB_btn = '1' and countB > 0 and currentB = 0 then
                    currentB          <= fifoB(headB);
                    vip_B             <= fifoB_vip(headB);
                    fifoB(headB)      <= 0;
                    fifoB_vip(headB)  <= '0';
                    headB             <= (headB + 1) mod FIFO_DEPTH;
                    countB            <= countB - 1;

                elsif doneB_btn = '1' then
                    currentB <= 0;
                    vip_B    <= '0';
                end if;

            end if;
        end if;
    end process;

    -- Output assignments
    currentA_out  <= currentA;
    currentB_out  <= currentB;
    recallA_count <= countA;
    recallB_count <= countB;
    nextA_out     <= nextA;
    nextB_out     <= nextB;
    nextVIP_out   <= nextVIP;
    is_vip_A      <= vip_A;
    is_vip_B      <= vip_B;

end Behavioral;
