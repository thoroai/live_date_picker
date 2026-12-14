defmodule DemoWeb.DemoComponents do
  @moduledoc """
  The demo's building blocks: an example card, a page header, a picker rendered from an example's settings, and
  helpers that read the form's values like a changeset would.

  An example's settings are a map with the picker's `:id` and `:type`, and optionally `:end`, `:tz`, `:static_tz`,
  `:min`, `:max`, `:seconds`, `:date_format`, `:time_format`, `:date_placeholder`, `:end_date_placeholder`,
  `:current_date` and `:required`, and `:errors` for an example whose picker shows errors, which get room below it.
  """
  use Phoenix.Component

  import DemoWeb.CoreComponents, only: [icon: 1]

  @doc """
  Renders a page's title and introduction.
  """
  attr :title, :string, required: true
  slot :inner_block, required: true

  def page_header(assigns) do
    ~H"""
    <header class="mb-10 max-w-3xl">
      <h1 class="text-3xl font-bold tracking-tight">{@title}</h1>
      <div class="mt-3 text-base-content/70">{render_slot(@inner_block)}</div>
    </header>
    """
  end

  @doc """
  Renders an example card: a title and note, its content, the values the form received, and its code.

  ## Arguments

    * `code` - the HEEx call behind the example, shown in a collapsed block.
  """
  attr :title, :string, required: true
  attr :note, :string, default: nil
  attr :code, :string, default: nil
  attr :class, :any, default: nil
  attr :errors, :boolean, default: false, doc: "leaves room below the content for the picker's error message"
  slot :inner_block, required: true

  slot :value do
    attr :label, :string, required: true
  end

  def example(assigns) do
    ~H"""
    <div class={["card border border-base-300 bg-base-200", @class]}>
      <div class="card-body gap-0">
        <h3 class="card-title text-base">{@title}</h3>
        <p :if={@note} class="mt-1 text-sm text-base-content/70">{@note}</p>
        <div class={["mt-4", @errors && "pb-12"]}>{render_slot(@inner_block)}</div>
        <dl
          :if={@value != []}
          class="mt-3 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-1 rounded-field bg-base-100 px-3 py-2 text-xs"
        >
          <%= for value <- @value do %>
            <dt class="text-base-content/50">{value.label}</dt>
            <dd class="font-mono break-all">{render_slot(value)}</dd>
          <% end %>
        </dl>
        <details :if={@code} class="group mt-3 text-xs">
          <summary class="flex w-fit cursor-pointer items-center gap-1 text-base-content/60 select-none hover:text-base-content">
            <.icon name="hero-chevron-right-mini" class="size-4 transition group-open:rotate-90" />
            Code
          </summary>
          <pre class="mt-2 overflow-x-auto rounded-field bg-base-100 p-3"><code>{@code}</code></pre>
        </details>
      </div>
    </div>
    """
  end

  @doc """
  Renders the picker an example's settings describe, in an example card that shows the form's values and the code.

  ## Arguments

    * `settings` - the example's settings, as described in the module docs.
    * `form` - the form holding the example's fields.
  """
  attr :title, :string, required: true
  attr :note, :string, default: nil
  attr :settings, :map, required: true
  attr :form, Phoenix.HTML.Form, required: true

  def picker_example(assigns) do
    ~H"""
    <.example
      title={@title}
      note={@note}
      code={snippet(@settings)}
      errors={Map.get(@settings, :errors, false)}
    >
      <LiveDatePicker.date_picker
        id={@settings.id}
        type={@settings.type}
        date_field={@form[@settings.id]}
        end_date_field={@settings[:end] && @form[@settings[:end]]}
        timezone={(@settings[:tz] && @form[@settings[:tz]]) || @settings[:static_tz]}
        seconds={Map.get(@settings, :seconds, true)}
        min={@settings[:min]}
        max={@settings[:max]}
        date_format={@settings[:date_format]}
        time_format={@settings[:time_format]}
        date_placeholder={@settings[:date_placeholder]}
        end_date_placeholder={@settings[:end_date_placeholder]}
        current_date={@settings[:current_date]}
        required={Map.get(@settings, :required, false)}
      />
      <:value label={if @settings[:end], do: "start", else: "value"}>
        {show_value(@form[@settings.id].value)}
      </:value>
      <:value :if={@settings[:end]} label="end">{show_value(@form[@settings[:end]].value)}</:value>
      <:value :if={@settings[:tz]} label="timezone">{@form[@settings[:tz]].value}</:value>
    </.example>
    """
  end

  @doc """
  Builds the HEEx call that renders an example's picker.
  """
  @spec snippet(map()) :: String.t()
  def snippet(settings) do
    attrs =
      [
        ~s(id="#{settings.id}"),
        "type={#{inspect(settings.type)}}",
        "date_field={@form[:#{settings.id}]}",
        settings[:end] && "end_date_field={@form[:#{settings[:end]}]}",
        settings[:tz] && "timezone={@form[:#{settings[:tz]}]}",
        settings[:static_tz] && ~s(timezone="#{settings[:static_tz]}"),
        settings[:min] && "min={#{inspect(settings[:min])}}",
        settings[:max] && "max={#{inspect(settings[:max])}}",
        settings[:current_date] && "current_date={#{inspect(settings[:current_date])}}",
        settings[:date_format] && ~s(date_format="#{settings[:date_format]}"),
        settings[:time_format] && ~s(time_format="#{settings[:time_format]}"),
        settings[:date_placeholder] && ~s(date_placeholder="#{settings[:date_placeholder]}"),
        settings[:end_date_placeholder] && ~s(end_date_placeholder="#{settings[:end_date_placeholder]}"),
        Map.get(settings, :seconds, true) || "seconds={false}",
        settings[:required] && "required"
      ]
      |> Enum.filter(&is_binary/1)
      |> Enum.map_join("\n", &("  " <> &1))

    "<LiveDatePicker.date_picker\n#{attrs}\n/>"
  end

  @doc """
  Reads the submitted values of the examples' fields into `values`, the way a changeset casts them.

  ## Arguments

    * `values` - the current values, keyed by field name.
    * `params` - the form's params.
    * `examples` - the settings of the examples in the form.
  """
  @spec cast(map(), map(), [map()]) :: map()
  def cast(values, params, examples) do
    Enum.reduce(examples, values, fn settings, values ->
      values
      |> put_param(params, settings.id, settings.type)
      |> put_param(params, settings[:end], settings.type)
      |> put_param(params, settings[:tz], :timezone)
    end)
  end

  @doc """
  Reads one submitted field into `values`, keyed like form params, leaving it alone when the params do not carry it.
  """
  @spec put_param(map(), map(), atom() | nil, Date | DateTime | :timezone) :: map()
  def put_param(values, _params, nil, _type), do: values

  def put_param(values, params, name, type) do
    key = to_string(name)

    case Map.fetch(params, key) do
      {:ok, raw} -> Map.put(values, key, parse(raw, type))
      :error -> values
    end
  end

  # Text that is not a date stays as the raw value, which the readout shows as invalid.
  defp parse("", _type), do: nil
  defp parse(raw, :timezone), do: raw

  defp parse(raw, Date) do
    case Date.from_iso8601(raw) do
      {:ok, date} -> date
      {:error, _reason} -> raw
    end
  end

  defp parse(raw, DateTime) do
    case DateTime.from_iso8601(raw) do
      {:ok, datetime, _offset} -> datetime
      {:error, _reason} -> raw
    end
  end

  @doc """
  Shows a form value: open, an ISO 8601 string, or the invalid text the picker sent.
  """
  @spec show_value(term()) :: String.t()
  def show_value(nil), do: "open"
  def show_value(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)
  def show_value(%Date{} = date), do: Date.to_iso8601(date)
  def show_value(raw) when is_binary(raw), do: "#{inspect(raw)} (not a date)"
end
