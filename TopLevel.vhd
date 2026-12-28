library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- ================================================================
-- TopLevel.vhd  v3  -  Queue System + VIP + Emergency + Debounce + Buzzer
-- Target : Nexys A7-100T
-- Clock  : CLK100MHZ (100 MHz)
-- ================================================================
--
-- +-----------------------------------------------------------------+
-- |                    SWITCH & BUTTON MAP                          |
-- +-----------------------------------------------------------------+
-- | SWITCHES                                                        |
-- |  SW15  EMERGENCY (leftmost)                                     |
-- |         UP   = halt all operations, LEDs blink 4 Hz, buzzer on |
-- |         DOWN = normal operation                                 |
-- |  SW14  MUTE buzzer                                              |
-- |         UP   = silence ding-dong on queue calls                 |
-- |         DOWN = ding-dong enabled                                |
-- |         Note: emergency alarm always sounds, cannot be muted    |
-- |  SW4   show recall count on display                             |
-- |          UP   = 7-seg shows  A_x | b_x  (recall slots used)    |
-- |  SW3   show remaining queue count on display                    |
-- |          UP   = 7-seg shows  A=xx | b=xx  (tickets remaining)   |
-- |          If SW3 and SW4 both ON: last toggled wins              |
-- |  SW2   VIP MODE (ticket issuance)                               |
-- |         UP   = BTNC issues a VIP ticket (SW0 ignored)           |
-- |         DOWN = BTNC issues normal ticket (A or B via SW0)       |
-- |  SW1   DONE channel select                                      |
-- |         SW1=0 -> BTND = done channel A                          |
-- |         SW1=1 -> BTND = done channel B                          |
-- |  SW0   TAKE / RECALL channel select                             |
-- |         SW0=0 -> BTNC = take A,  BTNL = recall A               |
-- |         SW0=1 -> BTNC = take B,  BTNL = recall B               |
-- |         (SW2=1 overrides SW0 for ticket issuance)               |
-- +-----------------------------------------------------------------+
-- | BUTTONS  (all buttons have 20 ms hardware debounce)             |
-- |  BTNU  call next ticket - channel A  -> buzzer ding-dong        |
-- |          VIP priority: VIP called before regular A              |
-- |          current != 0: skip current into recall FIFO            |
-- |  BTNL  recall / reset                                           |
-- |          short press + SW0=0 -> recall channel A                |
-- |          short press + SW0=1 -> recall channel B                |
-- |          hold 3 s            -> reset entire system             |
-- |  BTNC  issue ticket (take)                                      |
-- |          SW2=1 -> VIP ticket                                    |
-- |          SW2=0, SW0=0 -> channel A ticket                       |
-- |          SW2=0, SW0=1 -> channel B ticket                       |
-- |  BTNR  call next ticket - channel B  -> buzzer ding-dong        |
-- |          VIP priority: VIP called before regular B              |
-- |  BTND  done (finish serving current ticket)                     |
-- |          SW1=0 -> done channel A                                |
-- |          SW1=1 -> done channel B                                |
-- +-----------------------------------------------------------------+
-- | 7-SEGMENT DISPLAY                                               |
-- |  AN7-AN4 : "A xxx" current ticket channel A  (000=idle)         |
-- |  AN3-AN0 : "b xxx" current ticket channel B                     |
-- |  VIP     : "AA xx" / "bb xx" when serving a VIP ticket          |
-- |  Emergency: "EEEEEEEE" flashing at 4 Hz                         |
-- +-----------------------------------------------------------------+
-- | LED STATUS (normal mode)                                        |
-- |  LD15=A-done  LD14=A-serving  LD13=A-VIP  LD12=A-recall        |
-- |  LD11=A-noQ   LD10-LD8=recallCntA (3-bit binary)               |
-- |  LD7=B-done   LD6=B-serving   LD5=B-VIP   LD4=B-recall         |
-- |  LD3=B-noQ    LD2-LD1=recallCntB[2:1]  LD0=take blink          |
-- |  Emergency: all LEDs blink together at 4 Hz                     |
-- +-----------------------------------------------------------------+
-- | BUZZER  (PMOD JA)                                               |
-- |  JA pin1 (C17) -> Buzzer[+]   JA pin5 (GND) -> Buzzer[-]       |
-- |  Use an active buzzer; passive buzzers require ~100 ohm series  |
-- +-----------------------------------------------------------------+

entity TopLevel is
    Port (
        CLK100MHZ : in  STD_LOGIC;
        SW        : in  STD_LOGIC_VECTOR(15 downto 0);
        BTNC      : in  STD_LOGIC;   -- take ticket
        BTNU      : in  STD_LOGIC;   -- call next, channel A
        BTNL      : in  STD_LOGIC;   -- recall / hold-to-reset
        BTNR      : in  STD_LOGIC;   -- call next, channel B
        BTND      : in  STD_LOGIC;   -- done
        CPU_RESETN: in  STD_LOGIC;   -- CPU reset button (active LOW, pin C12)
        SEG       : out STD_LOGIC_VECTOR(6 downto 0);
        DP        : out STD_LOGIC;
        AN        : out STD_LOGIC_VECTOR(7 downto 0);
        LED       : out STD_LOGIC_VECTOR(15 downto 0);
        JA        : out STD_LOGIC_VECTOR(7 downto 0)
    );
end TopLevel;

architecture Behavioral of TopLevel is

    -- Emergency
    signal emergency    : STD_LOGIC;
    signal mute_sw      : STD_LOGIC;
    signal blink_sig    : STD_LOGIC := '0';
    constant BLINK_HALF : integer   := 12_500_000;  -- 4 Hz at 100 MHz
    signal blink_cnt    : integer range 0 to 12_500_000 := 0;

    -- Debounced button pulses
    signal take_p    : STD_LOGIC;
    signal arriveA_p : STD_LOGIC;
    signal arriveB_p : STD_LOGIC;
    signal done_p    : STD_LOGIC;
    signal recall_p  : STD_LOGIC;

    -- Gated signals (blocked during emergency)
    signal doneA_g    : STD_LOGIC;
    signal doneB_g    : STD_LOGIC;
    signal recallA_g  : STD_LOGIC;
    signal recallB_g  : STD_LOGIC;
    signal take_g     : STD_LOGIC;
    signal arriveA_g  : STD_LOGIC;
    signal arriveB_g  : STD_LOGIC;
    signal reset_g    : STD_LOGIC;

    -- Buzzer trigger: any arrive or recall event
    signal call_trigger : STD_LOGIC;
    signal buzzer_sig   : STD_LOGIC;

    -- QueueSystem display outputs
    signal seg_q : STD_LOGIC_VECTOR(6 downto 0);
    signal an_q  : STD_LOGIC_VECTOR(7 downto 0);
    signal led_q : STD_LOGIC_VECTOR(15 downto 0);

    -- 7-segment code for 'E' (active LOW, gfedcba)
    constant SEG_E : STD_LOGIC_VECTOR(6 downto 0) := "0000110";

    -- CPU reset synchronizer (2-FF for metastability)
    signal rst_sync  : STD_LOGIC_VECTOR(1 downto 0) := "11";
    signal reset_sig : STD_LOGIC := '0';

    component Debounce
        Generic (CLK_FREQ_HZ : integer := 100_000_000; DEBOUNCE_MS : integer := 20);
        Port (clk : in STD_LOGIC; btn_in : in STD_LOGIC; btn_pulse : out STD_LOGIC);
    end component;

    component BuzzerCtrl
        Generic (CLK_FREQ_HZ : integer := 100_000_000);
        Port (
            clk        : in  STD_LOGIC;
            call_pulse : in  STD_LOGIC;
            emergency  : in  STD_LOGIC;
            mute       : in  STD_LOGIC;
            buzzer_out : out STD_LOGIC
        );
    end component;

    component QueueSystem
        Port (
            clk            : in  STD_LOGIC;
            sw_ab          : in  STD_LOGIC;
            sw_vip         : in  STD_LOGIC;
            sw_show_queue  : in  STD_LOGIC;
            sw_show_recall : in  STD_LOGIC;
            resetcount     : in  STD_LOGIC;
            take_btn       : in  STD_LOGIC;
            arriveA_btn    : in  STD_LOGIC;
            arriveB_btn    : in  STD_LOGIC;
            doneA_btn      : in  STD_LOGIC;
            doneB_btn      : in  STD_LOGIC;
            recallA_btn    : in  STD_LOGIC;
            recallB_btn    : in  STD_LOGIC;
            seg            : out STD_LOGIC_VECTOR(6 downto 0);
            an             : out STD_LOGIC_VECTOR(7 downto 0);
            led            : out STD_LOGIC_VECTOR(15 downto 0)
        );
    end component;

begin

    emergency <= SW(15);
    mute_sw   <= SW(14);

    -- 4 Hz blink generator for emergency LED/display override
    process(CLK100MHZ)
    begin
        if rising_edge(CLK100MHZ) then
            if emergency = '0' then
                blink_cnt <= 0;
                blink_sig <= '0';
            elsif blink_cnt = BLINK_HALF then
                blink_cnt <= 0;
                blink_sig <= not blink_sig;
            else
                blink_cnt <= blink_cnt + 1;
            end if;
        end if;
    end process;

    -- Synchronize CPU_RESETN (active LOW) into clock domain
    process(CLK100MHZ)
    begin
        if rising_edge(CLK100MHZ) then
            rst_sync  <= rst_sync(0) & CPU_RESETN;
            reset_sig <= not rst_sync(1);  -- invert: LOW press -> HIGH reset pulse
        end if;
    end process;


    -- Debounce instances (one per button)
    U_DEB_C : Debounce generic map(100_000_000, 20) port map(CLK100MHZ, BTNC, take_p);
    U_DEB_U : Debounce generic map(100_000_000, 20) port map(CLK100MHZ, BTNU, arriveA_p);
    U_DEB_R : Debounce generic map(100_000_000, 20) port map(CLK100MHZ, BTNR, arriveB_p);
    U_DEB_D : Debounce generic map(100_000_000, 20) port map(CLK100MHZ, BTND, done_p);
    U_DEB_L : Debounce generic map(100_000_000, 20) port map(CLK100MHZ, BTNL, recall_p);

    -- Decode and gate all signals (blocked when emergency is active)
    doneA_g   <= done_p   when (SW(1)='0' and emergency='0') else '0';
    doneB_g   <= done_p   when (SW(1)='1' and emergency='0') else '0';
    recallA_g <= recall_p when (SW(0)='0' and emergency='0') else '0';
    recallB_g <= recall_p when (SW(0)='1' and emergency='0') else '0';
    take_g    <= take_p    and (not emergency);
    arriveA_g <= arriveA_p and (not emergency);
    arriveB_g <= arriveB_p and (not emergency);
    reset_g   <= reset_sig and (not emergency);

    -- Buzzer fires on any call or recall event
    call_trigger <= arriveA_g or arriveB_g or recallA_g or recallB_g;

    -- QueueSystem instance
    u_queue: QueueSystem
        port map(
            clk            => CLK100MHZ,
            sw_ab          => SW(0),
            sw_vip         => SW(2),
            sw_show_queue  => SW(3),   -- SW3: show remaining queue count
            sw_show_recall => SW(4),   -- SW4: show recall count
            resetcount     => reset_g,
            take_btn       => take_g,
            arriveA_btn    => arriveA_g,
            arriveB_btn    => arriveB_g,
            doneA_btn      => doneA_g,
            doneB_btn      => doneB_g,
            recallA_btn    => recallA_g,
            recallB_btn    => recallB_g,
            seg            => seg_q,
            an             => an_q,
            led            => led_q
        );

    -- BuzzerCtrl instance
    u_buzzer: BuzzerCtrl
        generic map(100_000_000)
        port map(
            clk        => CLK100MHZ,
            call_pulse => call_trigger,
            emergency  => emergency,
            mute       => mute_sw,
            buzzer_out => buzzer_sig
        );

    JA(0)          <= buzzer_sig;
    JA(7 downto 1) <= (others => '0');

    -- Output mux: emergency overrides display, LEDs and buzzer
    SEG <= SEG_E      when emergency='1' else seg_q;
    AN  <= "00000000" when (emergency='1' and blink_sig='1') else  -- all 8 digits show 'E'
           "11111111" when (emergency='1' and blink_sig='0') else  -- all off
           an_q;
    DP  <= '1';  -- decimal point always off

    LED <= (others => blink_sig) when emergency='1' else led_q;

end Behavioral;
