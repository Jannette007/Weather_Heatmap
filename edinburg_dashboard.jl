###########################################################
#  Advanced Julia Macro Demo: Weather Heatmap Dashboard   #
#  Location: Edinburg, TX                                 #
###########################################################

module WeatherDashboard

using GLMakie
using HTTP
using JSON3
using Dates

const OPEN_METEO_ARCHIVE = "https://archive-api.open-meteo.com/v1/archive"

"""
    fetch_temperature_matrix(lat, lon; days=14, timezone="auto")

Fetch hourly 2m temperature data for the past `days` (approx)
for the given latitude/longitude using the Open-Meteo
Historical Weather API.

Note: Open-Meteo's historical data has about a 5-day delay,
so the most recent few days might not yet be available.
"""
function fetch_temperature_matrix(lat, lon; days::Int=14, timezone::AbstractString="auto")
    # Today (UTC date)
    today = Dates.today()

    # According to Open-Meteo docs, historical data can lag ~5 days.
    # We'll end 5 days before today to be safe.
    end_date   = today - Day(5)
    start_date = end_date - Day(days - 1)

    start_str = string(start_date)
    end_str   = string(end_date)

    # Build the API URL
    url = string(
        OPEN_METEO_ARCHIVE,
        "?latitude=",   lat,
        "&longitude=",  lon,
        "&start_date=", start_str,
        "&end_date=",   end_str,
        "&hourly=temperature_2m",
        "&timezone=",   timezone
    )

    println("Fetching data from:\n  ", url)

    resp = HTTP.get(url)
    if resp.status != 200
        error("Open-Meteo request failed with status $(resp.status)")
    end

    data = JSON3.read(String(resp.body))

    # Extract hourly times and temperatures
    hourly = data["hourly"]
    temps_vec = Float64.(hourly["temperature_2m"])
    times_vec = String.(hourly["time"])

    n_hours = length(temps_vec)
    hours_per_day = 24
    n_days = n_hours ÷ hours_per_day

    if n_days == 0
        error("Not enough data returned to form full days.")
    end

    # Keep only full days (trim any extra hours)
    keep = n_days * hours_per_day
    temps_vec = temps_vec[end-keep+1:end]
    times_vec = times_vec[end-keep+1:end]

    # Reshape temperatures into a 24 × n_days matrix (rows: hours, cols: days)
    temp_matrix = reshape(temps_vec, hours_per_day, n_days)

    # Extract one date string per day for labeling the x-axis
    # Times are like "2025-11-15T00:00"
    date_strings = unique(first.(split.(times_vec, 'T')))
    # Ensure length matches n_days (take the last n_days, just in case)
    date_strings = date_strings[end-n_days+1:end]

    return temp_matrix, date_strings
end


"""
    run_dashboard(config::NamedTuple)

Run the weather dashboard using a NamedTuple configuration:

    run_dashboard((lat=26.3, lon=-98.16, days=14, city="Edinburg, TX"))

This function:
  - Fetches the temperature matrix
  - Builds a Makie heatmap
  - Animates the heatmap by revealing columns over time
"""
function run_dashboard(config::NamedTuple)
    lat  = get(config, :lat,  26.3)
    lon  = get(config, :lon, -98.16)
    days = get(config, :days, 14)
    city = get(config, :city, "Location")

    # Fetch data
    temps, dates = fetch_temperature_matrix(lat, lon; days=days)

    n_hours, n_days = size(temps)

    # Create Makie figure and axis
    fig = Figure(resolution = (900, 500))
    ax  = Axis(fig[1, 1],
        xlabel = "Day",
        ylabel = "Hour of day",
        title  = "Temperature Heatmap – $(city)"
    )

    # Observable matrix for animation (start as NaNs)
    temp_obs = Observable(fill(NaN, n_hours, n_days))

    # Heatmap: x = day index, y = hour (0–23), color = °C
    hm = heatmap!(ax,
        1:n_days,           # x
        0:n_hours-1,        # y
        temp_obs;           # z matrix
        colormap = :thermal
    )

    Colorbar(fig[1, 2], hm, label = "Temperature (°C)")

    # Label x-axis with date strings (might want fewer ticks if too crowded)
    ax.xticks = (1:n_days, dates)

    # Slight padding for aesthetics
    ax.xlabelpadding = 10
    ax.ylabelpadding = 10

        display(fig)

    # Animation: reveal one day's column at a time (blocking)
    println("Animating heatmap...")
    for j in 1:n_days
        # Copy current matrix, fill column j with actual temps
        current = temp_obs[]
        current[:, j] .= temps[:, j]
        temp_obs[] = current  # reassign to trigger update

        sleep(0.2) # seconds between columns (adjust for speed)
    end
    println("Animation finished. Close the window to exit.")

    # Keep Julia alive while the window is open
    while isopen(fig.scene)
        sleep(0.1)
    end

    return nothing
end


end # module WeatherDashboard

###########################################################
# Macro definition (advanced): @weather_dashboard (…)
###########################################################

using .WeatherDashboard

"""
    @weather_dashboard (lat=..., lon=..., days=..., city="...")

High-level macro that builds and runs the *entire* dashboard.

Example:

    @weather_dashboard (lat=26.3, lon=-98.16, days=14, city="Edinburg, TX")

The argument is a NamedTuple literal. The macro expands to:

    WeatherDashboard.run_dashboard((lat=..., lon=..., days=..., city=...))
"""
macro weather_dashboard(config)
    return quote
        WeatherDashboard.run_dashboard($(esc(config)))
    end
end

###########################################################
# Entry point: Edinburg, TX dashboard
###########################################################

# Edinburg, Texas is at roughly 26.3°N, -98.16°W.
# This call is all YOU write in your "demo" code:
@weather_dashboard (lat=26.3, lon=-98.16, days=14, city="Edinburg, TX")
