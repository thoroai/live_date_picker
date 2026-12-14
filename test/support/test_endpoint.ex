defmodule LiveDatePicker.TestRouter do
  @moduledoc false
  use Phoenix.Router

  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:fetch_session)
  end

  scope "/" do
    pipe_through(:browser)
    live("/test/date-picker", LiveDatePicker.DatePickerTestLive)
  end
end

defmodule LiveDatePicker.TestEndpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :live_date_picker

  @session_options [store: :cookie, key: "_live_date_picker_test", signing_salt: "live_date_picker"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])

  plug(Plug.Session, @session_options)
  plug(LiveDatePicker.TestRouter)
end

defmodule LiveDatePicker.ConnCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ConnTest
      import Plug.Conn

      @endpoint LiveDatePicker.TestEndpoint
    end
  end

  setup do
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
