require "./spec_helper"

describe "IndependentLine" do
  it "classifies lines the quick and full reads take" do
    cases = [
      {"plain \e[1mbold\e[m tail", false, true},
      {"\e[38;2;1;2;3m│\e[m 世界", false, true},
      {"x\e[?25h", false, true},
      {"", false, true},
      {"\e[1mbold\e[22m", false, true}, # the last style is no reset: read in full
      {"x\e]8;;https://x.y\alink\e]8;;\a", false, true},
      {"x\e]8;;https://x.y\e\\link\e]8;;\e\\y", false, true},
      {"x\e]8;;\ay", false, true},
      {"x\e]0;title\a", false, true},                       # an OSC other than a link: read in full
      {"e\u0301", false, true},                             # a mark after its base
      {"\e[1mbold", false, false},                          # a style left open
      {"\e[1mbold", true, true},                            # the same on the last line
      {"x\e]8;;https://x.y\alink", false, false},           # a link left open
      {"x\e]8;id=1;\ay", false, false},                     # a link closed with params, which stay
      {"x\e]8;;https://x.y\e[1m\a\e]8;;\ay", false, false}, # a link cut short by a sequence
      {"x\e]8;;", false, false},                            # a link left unterminated
      {"x\e_Gx\e\\", false, false},                         # a sequence waiting for a cell
      {"x\e_Gx\e\\", true, false},                          # the same on the last line
      {"x\e[1", false, false},                              # a sequence left open
      {"x\e[0\e[7m", false, false},                         # a sequence cut short by the next
      {"\u0301x\e[m", false, false},                        # a mark for the line above
      {"\u0301x", true, false},                             # the same on the last line
      {"\e[m\u0301x", false, false},                        # the same, after a sequence
      {"\t\u0301x", false, false},                          # the same, after a control
      {"x\e4\xb8", false, false},                           # a cut-off rune
    ]

    [
      Ultraviolet::DEFAULT_WIDTH_METHOD,
      Ultraviolet::GRAPHEME_WIDTH_METHOD,
    ].each do |method|
      cases.each do |line, last, want|
        got = Ultraviolet.independent_line(method, line, last)
        got.should eq(want), "line #{line.inspect}, last #{last}"
      end
    end
  end

  it "draws independent lines the same alone as in the whole string" do
    harmless = [
      "plain", "x", " ", "e\u0301", "1\ufe0f\u20e3", "世界", "😀", "\u00a0",
      "\e[1mbold\e[m", "\e[38;5;196mred\e[0m", "\e[48;2;10;20;30m bg \e[m",
      "\e[1;4mboth\e[22;24m", "\e[1m\e[m",
      "\e]8;;https://x.y\alink\e]8;;\a",
      "\e]8;;https://x.y/Ü\e\\link\e]8;;\e\\", # Ü ends in 0x9c, the 8-bit ST
      "\e[?25h", "\e7", "\e]0;title\a", "\e]0;title\e\\", "\t", "\r",
    ]
    harmful = [
      "\e[7m", "\e]8;;https://x.y\a", "\e]8;id=1;\a",
      "\e_Gx\e\\", "\eP1$r\e\\", "\e[1", "\e]0;title", "\e",
      "\xe4\xb8", "\x9d", "\u0301", "\u200d", "\ufe0f",
      "\u009b", "\u009d", "\u0090", "\u009f",
    ]

    [
      Ultraviolet::DEFAULT_WIDTH_METHOD,
      Ultraviolet::GRAPHEME_WIDTH_METHOD,
    ].each do |method|
      rng = Random.new(42)
      runs = 20_000
      independent = 0
      runs.times do
        lines = Array(String).new(rng.rand(1..4)) do
          String.build do |io|
            rng.rand(0...6).times do
              if rng.rand(0...5) == 0
                io << harmful[rng.rand(harmful.size)]
              else
                io << harmless[rng.rand(harmless.size)]
              end
            end
          end
        end

        ok = true
        lines.each_with_index do |line, y|
          ok = false unless Ultraviolet.independent_line(method, line, y == lines.size - 1)
        end
        next unless ok
        independent += 1

        w = rng.rand(1..20)
        h = lines.size
        whole = Ultraviolet::ScreenBuffer.new(w, h, method)
        Ultraviolet::StyledString.new(lines.join("\n")).draw(whole, whole.bounds)
        apart = Ultraviolet::ScreenBuffer.new(w, h, method)
        lines.each_with_index do |line, y|
          Ultraviolet::StyledString.new(line).draw(apart, Ultraviolet.rect(0, y, w, 1))
        end
        h.times do |y|
          apart.line_at(y).cells.should eq(whole.line_at(y).cells),
            "width #{w}, lines #{lines.inspect}, line #{y}"
        end
      end
      independent.should be >= runs // 4
    end
  end
end
