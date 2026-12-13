require "./spec_helper"

describe Ultraviolet::ImageEncoding do
  it "exposes the ITerm predicate used by the renderer" do
    Ultraviolet::ImageEncoding::ITerm.i_term?.should be_true
    Ultraviolet::ImageEncoding::ITerm.to_s.should_not be_empty
  end
end
