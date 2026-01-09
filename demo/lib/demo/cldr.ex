defmodule Demo.Cldr do
  @moduledoc false
  use Cldr, otp_app: :demo, providers: [Cldr.Number, Cldr.Calendar, Cldr.DateTime]
end
