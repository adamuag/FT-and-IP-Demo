"""Interactive image processing laboratory."""

import numpy as np
import plotly.graph_objects as go
import streamlit as st
from plotly.subplots import make_subplots
from skimage import data

from image_processing import (
    compare_convolution,
    fft_filter,
    frequency_mask,
    grayscale,
    is_color,
    load_image,
    normalize,
    otsu_threshold,
    add_noise,
    denoise_image,
    blur_image,
    detect_edges,
    geometric_transform,
    threshold_segment,
    find_image_contours,
    hough_lines,
    hough_circles,
    convolution_kernel,
    place_kernel,
    periodic_convolve,
    nyquist_filter,
    alias_frequency,
    sample_and_reconstruct,
    label_regions,
    region_image,
)
from theory import DOCUMENTS, NOTES

st.set_page_config(page_title="Image Processing Lab", page_icon="◉", layout="wide")


@st.cache_data(show_spinner=False)
def read_upload(contents, filename):
    return load_image(contents, filename)


@st.cache_data(show_spinner=False)
def run_fft(image, kind, profile, cutoff, width):
    mask = frequency_mask(image.shape, kind, profile, cutoff, width)
    spectrum, masked, result = fft_filter(image, mask)
    return mask, spectrum, masked, result


@st.cache_data(show_spinner=False)
def run_comparison(image, operation, filter_size):
    return compare_convolution(image, operation, filter_size)


@st.cache_data(show_spinner=False)
def run_noise(image, noise_type, amount, probability, seed):
    return add_noise(image, noise_type, amount, probability, seed)


@st.cache_data(show_spinner=False)
def run_denoise(image, method, strength, size):
    return denoise_image(image, method, strength, size)


@st.cache_data(show_spinner=False)
def run_blur(image, method, size, sigma):
    return blur_image(image, method, size, sigma)


@st.cache_data(show_spinner=False)
def run_edges(image, method, size):
    return detect_edges(image, method, size)


@st.cache_data(show_spinner=False)
def run_geometric(image, transform, angle, scale, offset_x, offset_y):
    return geometric_transform(image, transform, angle, scale, offset_x, offset_y)


@st.cache_data(show_spinner=False)
def run_threshold_segment(image, threshold):
    return threshold_segment(image, threshold)


@st.cache_data(show_spinner=False)
def run_find_contours(image, threshold):
    return find_image_contours(image, threshold)


@st.cache_data(show_spinner=False)
def run_hough_lines(image, edge_sigma, peak_count):
    return hough_lines(image, edge_sigma, peak_count)


@st.cache_data(show_spinner=False)
def run_hough_circles(image, radius_min, radius_max, peak_count):
    return hough_circles(image, radius_min, radius_max, peak_count)


def image_plot(image, title, scale="Gray", color_title="Intensity", limits=None):
    options = {}
    if limits is not None:
        options.update(zmin=limits[0], zmax=limits[1])
    figure = go.Figure(go.Heatmap(
        z=image, colorscale=scale, colorbar={"title": color_title, "thickness": 10},
        hovertemplate="x=%{x}<br>y=%{y}<br>value=%{z:.4g}<extra></extra>",
        **options,
    ))
    figure.update_layout(title=title, margin=dict(l=45, r=10, t=55, b=40), height=335)
    figure.update_xaxes(title="x (pixels)", constrain="domain")
    figure.update_yaxes(title="y (pixels)", autorange="reversed", scaleanchor="x", scaleratio=1)
    return figure


def display_image(image, title):
    if is_color(image):
        st.markdown(f"**{title}**")
        rgb = normalize(image[..., :3])
        if image.shape[-1] == 4:
            alpha = image[..., 3].astype(float)
            if np.issubdtype(image.dtype, np.integer):
                alpha /= np.iinfo(image.dtype).max
            alpha = np.clip(alpha, 0, 1)
            rgb = rgb * alpha[..., None] + (1 - alpha[..., None])
        st.image(rgb, use_container_width=True)
    else:
        st.plotly_chart(image_plot(image, title), use_container_width=True)


def choose_index(label, size, key):
    if size == 1:
        st.sidebar.caption(f"{label}: 0")
        return 0
    return st.sidebar.slider(label, 0, size - 1, 0, key=key)


def open_documentation(title):  # no-test-required: UI only
    st.session_state["doc_origin"] = st.session_state["page"]
    st.session_state["doc_section"] = title
    st.session_state["page"] = "Documentation"


def return_from_documentation():  # no-test-required: UI only
    st.session_state["page"] = st.session_state["doc_origin"]


def doc_links(place, *titles):  # no-test-required: UI only
    for title in titles:
        st.button(f"📖 More details: {title}", key=f"doc_{place}_{title}", type="tertiary",
                  on_click=open_documentation, args=(title,))


def sidebar_image():
    st.sidebar.title("Image Processing Lab")
    page = st.sidebar.radio("Explore", ["Fourier filtering", "Fourier intuition", "Intensity & filtering", "Documentation"], key="page")
    st.sidebar.divider()
    if "image_data" not in st.session_state:
        st.session_state["image_data"] = data.camera()
        st.session_state["image_name"] = "Sample: camera"
    upload = st.sidebar.file_uploader("Image or array", type=["png", "jpg", "jpeg", "npy"])
    if upload is not None:
        try:
            image = read_upload(upload.getvalue(), upload.name)
            st.session_state["image_data"] = image
            st.session_state["image_name"] = upload.name
        except (ValueError, OSError, EOFError) as error:
            st.sidebar.error(f"Could not load image: {error}")
    image = st.session_state["image_data"]
    st.sidebar.caption(st.session_state["image_name"])
    st.sidebar.markdown(f"**Shape** `{image.shape}`  \n**Data type** `{image.dtype}`  \n**Range** `{image.min():.5g}` to `{image.max():.5g}`")
    active = image
    if image.ndim == 3:
        initial = 0 if is_color(image) else 1
        layout = st.sidebar.radio("3D array layout", ["Color (Y, X, C)", "Volume (Z, Y, X)"], index=initial, key=f"layout_{image.shape}") if image.shape[-1] in (3, 4) else "Volume (Z, Y, X)"
        if layout == "Volume (Z, Y, X)":
            active = image[choose_index("Slice (Z)", image.shape[0], f"z_{image.shape}")]
    elif image.ndim == 4:
        frame = choose_index("Frame (T)", image.shape[0], f"t_{image.shape}")
        depth = choose_index("Slice (Z)", image.shape[1], f"z_{image.shape}")
        active = image[frame, depth]
    convert = st.sidebar.toggle("Display RGB as grayscale", value=False)
    if is_color(active):
        st.sidebar.caption("Frequency and intensity operations use grayscale luminance.")
    preview = grayscale(active) if convert and is_color(active) else active
    return page, preview, normalize(grayscale(active))


def fourier_page(preview, image):
    st.title("Fourier filtering")
    st.caption("Explore how frequency-domain masks change the spatial image.")
    doc_links("fourier", "Fourier transform and frequency filtering", "Image loading and dimensionality")
    controls = st.columns(4)
    kind = controls[0].selectbox("Filter type", ["Low-pass", "High-pass", "Band-pass"])
    profile = controls[1].selectbox("Filter shape", ["Ideal", "Gaussian"])
    st.caption(f"**{kind}:** {NOTES['filter'][kind]}  \n**{profile}:** {NOTES['profile'][profile]}")
    max_radius = float(max(1, int(np.ceil(np.hypot(image.shape[0] // 2, image.shape[1] // 2)))))
    cutoff = controls[2].slider("Cutoff radius D₀ (frequency bins)", 0.1, max_radius, min(30.0, max_radius), 0.1)
    width = controls[3].slider("Band width (frequency bins)", 0.1, max_radius, min(20.0, max_radius), 0.1, disabled=kind != "Band-pass")
    mask, spectrum, masked, filtered = run_fft(image, kind, profile, cutoff, width)
    columns = st.columns(3)
    with columns[0]:
        display_image(preview, "Original spatial image")
    with columns[1]:
        st.plotly_chart(image_plot(20 * np.log1p(np.abs(spectrum)), "Log-magnitude spectrum", "Magma", "Magnitude"), use_container_width=True)
    with columns[2]:
        st.plotly_chart(image_plot(filtered, "Filtered spatial image"), use_container_width=True)
    columns = st.columns(2)
    with columns[0]:
        st.plotly_chart(image_plot(mask, "Frequency mask", "Viridis", "Gain", (0, 1)), use_container_width=True)
    with columns[1]:
        st.plotly_chart(image_plot(20 * np.log1p(np.abs(masked)), "Masked log-magnitude spectrum", "Magma", "Magnitude"), use_container_width=True)

    st.divider()
    st.subheader("How to read these visualizations")
    st.markdown("""
The Fourier transform represents the image as a sum of sinusoidal spatial patterns. The log-magnitude spectrum places the
zero-frequency (mean-intensity) component at the center: bright points near the center encode slow, smooth variations,
while points farther away encode fine edges and texture.

- **Filter type:** Low-pass keeps slow variations and suppresses detail, high-pass preserves edges and removes smooth
  shading, and band-pass keeps a selected range of spatial frequencies.
- **Filter shape:** An ideal filter creates a hard cutoff, which can introduce ringing artifacts. A Gaussian filter
  transitions gradually and usually looks more natural.
- **Cutoff radius:** Increase it to retain more high-frequency detail; decrease it for stronger smoothing.
- **Band width:** This is most important for band-pass filtering. A narrow band isolates specific scales, while a wider
  band retains more surrounding frequencies.

The mask and masked spectrum show exactly which frequency components were retained before the inverse FFT reconstructs
the filtered spatial image. Try a small Gaussian cutoff change first, then switch to ideal filtering to compare the
sharp edge and ringing behavior.
""")


def signal_values(waves, sweep_frequency=None):
    count = 512
    time = np.arange(count) / count
    components = []
    for index, (frequency, amplitude, phase) in enumerate(waves):
        if index == 0 and sweep_frequency is not None:
            frequency = sweep_frequency
        components.append(amplitude * np.sin(2 * np.pi * frequency * time + phase))
    signal = np.sum(components, axis=0)
    frequencies = np.fft.rfftfreq(count, d=1 / count)
    amplitude = 2 * np.abs(np.fft.rfft(signal)) / count
    amplitude[0] /= 2
    amplitude[-1] /= 2
    return time, components, signal, frequencies, amplitude


def convolution_section(time, values):  # no-test-required: UI only
    st.subheader("Convolution, step by step")
    doc_links("convolution", "1D convolution and Nyquist filtering")
    controls = st.columns(2)
    kind = controls[0].selectbox("Kernel", ["Moving average", "Gaussian"], key="conv_kind")
    width = controls[1].slider("Kernel width (samples)", 3, 101, 41, 2, key="conv_width")
    st.caption(NOTES["kernel"][kind])
    count = len(values)
    kernel = convolution_kernel(kind, width)
    output = periodic_convolve(values, kernel)

    def moving_traces(position):
        built = np.where(np.arange(count) <= position, output, np.nan)
        return [
            go.Scatter(x=time, y=place_kernel(kernel, position, count), name="Sliding kernel",
                       fill="tozeroy", line=dict(color="#e57c3a")),
            go.Scatter(x=time, y=built, name="Output so far", line=dict(color="#0e8e87", width=3)),
            go.Scatter(x=[time[position]], y=[output[position]], name="Current output", mode="markers",
                       marker=dict(color="#e57c3a", size=11)),
        ]

    figure = make_subplots(rows=3, cols=1, shared_xaxes=True, vertical_spacing=0.09, row_heights=[0.38, 0.24, 0.38],
                           subplot_titles=("Input signal", "Kernel at the current shift", "Convolution output"))
    figure.add_trace(go.Scatter(x=time, y=values, name="Input", line=dict(color="#292c32")), row=1, col=1)
    for row, trace in zip((2, 3, 3), moving_traces(count // 4)):
        figure.add_trace(trace, row=row, col=1)
    positions = [*range(0, count, 8), count - 1]
    figure.frames = [go.Frame(name=str(position), data=moving_traces(position), traces=[1, 2, 3])
                     for position in positions]
    limit = max(float(np.abs(values).max()), 0.1) * 1.1
    figure.update_yaxes(range=[-limit, limit], row=1, col=1)
    figure.update_yaxes(range=[0, float(kernel.max()) * 1.2], row=2, col=1)
    figure.update_yaxes(range=[-limit, limit], row=3, col=1)
    figure.update_xaxes(title="Position / time (intervals)", row=3, col=1)
    figure.update_layout(height=620, margin=dict(l=45, r=20, t=70, b=90), legend=dict(orientation="h", y=1.12),
                         updatemenus=[dict(type="buttons", direction="right", x=0, y=-0.14, buttons=[
                             dict(label="Play convolution", method="animate", args=[None, {"frame": {"duration": 90, "redraw": True}, "transition": {"duration": 0}, "fromcurrent": True}]),
                             dict(label="Pause", method="animate", args=[[None], {"frame": {"duration": 0, "redraw": False}, "mode": "immediate", "transition": {"duration": 0}}]),
                         ])])
    st.plotly_chart(figure, use_container_width=True)

    frequencies = np.arange(33)
    response = make_subplots(specs=[[{"secondary_y": True}]])
    for label, data_values, color in (("Input amplitude", values, "#b8bcc4"), ("Output amplitude", output, "#0e8e87")):
        response.add_trace(go.Bar(x=frequencies, y=2 * np.abs(np.fft.rfft(data_values))[:33] / count,
                                  name=label, marker_color=color))
    gain = np.abs(np.fft.rfft(place_kernel(kernel, 0, count)))[:33]
    response.add_trace(go.Scatter(x=frequencies, y=gain, name="Kernel gain", line=dict(color="#e57c3a")),
                       secondary_y=True)
    response.update_xaxes(title="Frequency (cycles / interval)")
    response.update_yaxes(title="Amplitude", secondary_y=False)
    response.update_yaxes(title="Gain", range=[0, 1.05], secondary_y=True)
    response.update_layout(title="Convolution theorem: output spectrum = input spectrum × kernel spectrum",
                           height=360, barmode="group", legend=dict(orientation="h", y=-0.25))
    st.plotly_chart(response, use_container_width=True)
    st.markdown("""
Each output point is the weighted sum of the input under the kernel. The signal is treated as periodic, so the kernel
wraps around the ends. A wider kernel removes more of the higher frequencies.
""")


def nyquist_section(waves):  # no-test-required: UI only
    st.subheader("Nyquist sampling and filtering")
    doc_links("nyquist", "1D convolution and Nyquist filtering")
    controls = st.columns(2)
    sampling_rate = controls[0].slider("Sampling rate (samples / interval)", 4, 80, 20, key="sampling_rate")
    filtering = controls[1].toggle("Apply Nyquist (anti-aliasing) filter before sampling", key="nyquist_filter")
    nyquist = sampling_rate / 2
    time, _, original, frequencies, original_amplitude = signal_values(waves)
    sampled_waves = nyquist_filter(waves, sampling_rate) if filtering else waves
    sample_times, samples, reconstructed = sample_and_reconstruct(sampled_waves, sampling_rate, len(time))
    reconstructed_amplitude = 2 * np.abs(np.fft.rfft(reconstructed)) / len(time)
    reconstructed_amplitude[0] /= 2

    st.markdown(f"**Nyquist frequency:** {nyquist:g} cycles / interval")
    for index, (frequency, amplitude, _) in enumerate(waves):
        if amplitude == 0 or frequency < nyquist:
            continue
        if filtering:
            st.info(f"Wave {index + 1} ({frequency} cycles) is removed by the filter.")
        elif frequency == nyquist:
            st.warning(f"Wave {index + 1} is exactly at the Nyquist frequency, so its samples depend on its phase.")
        else:
            st.warning(f"Wave {index + 1} ({frequency} cycles) aliases to {alias_frequency(frequency, sampling_rate)} cycles.")

    figure = make_subplots(rows=1, cols=2, subplot_titles=("Sampling and reconstruction", "Spectrum"))
    figure.add_trace(go.Scatter(x=time, y=original, name="Original", line=dict(color="#b8bcc4", width=3)), row=1, col=1)
    figure.add_trace(go.Scatter(x=time, y=reconstructed, name="Reconstructed", line=dict(color="#0e8e87")), row=1, col=1)
    figure.add_trace(go.Scatter(x=sample_times, y=samples, name="Samples", mode="markers",
                                marker=dict(color="#e57c3a", size=8)), row=1, col=1)
    figure.add_trace(go.Bar(x=frequencies, y=original_amplitude, name="Original spectrum", marker_color="#b8bcc4"), row=1, col=2)
    figure.add_trace(go.Bar(x=frequencies, y=reconstructed_amplitude, name="Reconstructed spectrum",
                            marker_color="#0e8e87"), row=1, col=2)
    figure.add_vline(x=nyquist, line_dash="dash", line_color="#e57c3a", row=1, col=2)
    figure.update_xaxes(title="Position / time (intervals)", row=1, col=1)
    figure.update_xaxes(title="Frequency (cycles / interval)", range=[0, 42], row=1, col=2)
    figure.update_layout(height=450, barmode="group", legend=dict(orientation="h", y=-0.22))
    st.plotly_chart(figure, use_container_width=True)
    st.markdown("""
Sampling can only represent frequencies below half the sampling rate. Higher frequencies **alias**: they reappear as
false low frequencies that cannot be removed afterwards. The Nyquist filter is an ideal low-pass that removes them
*before* sampling, trading lost detail for a reconstruction without false patterns.
""")


def intuition_page():
    st.title("Fourier intuition")
    st.caption("Build a signal from waves, then explore its spectrum, convolution and sampling.")
    waves = []
    columns = st.columns(3)
    for index, column in enumerate(columns):
        with column:
            st.subheader(f"Wave {index + 1}")
            frequency = st.slider("Frequency (cycles / interval)", 1, 30, [3, 8, 15][index], key=f"wave_freq_{index}")
            amplitude = st.slider("Amplitude", 0.0, 2.0, [1.0, 0.6, 0.35][index], 0.05, key=f"wave_amp_{index}")
            phase = st.slider("Phase (radians)", -3.14, 3.14, 0.0, 0.01, key=f"wave_phase_{index}")
            waves.append((frequency, amplitude, phase))
    time, components, signal, frequencies, amplitudes = signal_values(waves)
    decomposition_tab, convolution_tab, nyquist_tab = st.tabs(["Wave decomposition", "Convolution", "Nyquist filtering"])
    with convolution_tab:
        convolution_section(time, signal)
    with nyquist_tab:
        nyquist_section(waves)
    colors = ["#0e8e87", "#e57c3a", "#5c71c4"]
    figure = make_subplots(rows=1, cols=2, subplot_titles=("Spatial / time-domain signal", "Frequency-domain amplitude"))
    for index, component in enumerate(components):
        figure.add_trace(go.Scatter(x=time, y=component, name=f"Wave {index + 1}", line=dict(color=colors[index], width=1.5)), row=1, col=1)
    figure.add_trace(go.Scatter(x=time, y=signal, name="Sum", line=dict(color="#292c32", width=3)), row=1, col=1)
    figure.add_trace(go.Bar(x=frequencies, y=amplitudes, name="FFT amplitude", marker_color="#0e8e87"), row=1, col=2)
    frames = []
    for sweep in range(1, 31):
        _, updated, combined, _, fft_amplitude = signal_values(waves, sweep)
        frames.append(go.Frame(name=str(sweep), data=[
            *[go.Scatter(y=component) for component in updated],
            go.Scatter(y=combined), go.Bar(y=fft_amplitude),
        ], traces=[0, 1, 2, 3, 4]))
    figure.frames = frames
    figure.update_xaxes(title="Position / time (intervals)", row=1, col=1)
    figure.update_yaxes(title="Amplitude", range=[-sum(w[1] for w in waves) - 0.2, sum(w[1] for w in waves) + 0.2], row=1, col=1)
    figure.update_xaxes(title="Frequency (cycles / interval)", range=[0, 32], row=1, col=2)
    figure.update_yaxes(title="FFT amplitude", range=[0, max(0.2, sum(w[1] for w in waves) * 1.1)], row=1, col=2)
    figure.update_layout(height=470, margin=dict(l=45, r=20, t=70, b=80), legend=dict(orientation="h", y=1.16), updatemenus=[dict(type="buttons", direction="right", x=0, y=-0.2, buttons=[
        dict(label="Play sweep", method="animate", args=[None, {"frame": {"duration": 140, "redraw": True}, "transition": {"duration": 0}, "fromcurrent": True}]),
        dict(label="Pause", method="animate", args=[[None], {"frame": {"duration": 0, "redraw": False}, "mode": "immediate", "transition": {"duration": 0}}]),
    ])])
    with decomposition_tab:
        doc_links("waves", "Animated Fourier wave decomposition")
        st.plotly_chart(figure, use_container_width=True)
        decomposition_notes()


def decomposition_notes():  # no-test-required: static text
    st.subheader("How to read this decomposition")
    st.markdown("""
Any periodic 1D signal can be approximated by adding sine or cosine components of different frequencies. Here, the
left plot shows each constituent wave and their sum. The right plot shows the FFT amplitude: each spike identifies a
frequency present in the combined signal, and its height indicates the component's strength.

- **Frequency** changes how many cycles occur in the interval. Larger values move the corresponding FFT spike to the
  right.
- **Amplitude** changes the height of a wave in the spatial plot and the corresponding FFT spike.
- **Phase** shifts a wave left or right. It generally does not change a standard magnitude FFT plot, but it does change
  how the components reinforce or cancel in the combined signal.
- **Play sweep** temporarily moves the first wave through frequencies 1–30, demonstrating how changing one sinusoidal
  component produces a changing waveform and a shifting spectral spike.

When two or more waves overlap, they interfere constructively or destructively. Removing or attenuating a frequency
changes the reconstructed signal in the same way that filtering an FFT spectrum changes an image.
""")


def show_regions(image, mask, key):  # no-test-required: UI only
    st.subheader("Segmented regions")
    st.caption("Each image highlights one group of edge-connected foreground pixels and dims everything else.")
    min_size = st.number_input("Minimum region size (pixels)", 1, mask.size, min(50, mask.size), key=f"{key}_min_size")
    labels, regions = label_regions(mask, min_size)
    hidden = int(labels.max()) - len(regions)
    st.caption(f"{len(regions)} regions, largest first | {hidden} smaller regions hidden")
    if not regions:
        st.info("No regions to show. Lower the minimum size or the threshold.")
        return
    per_page = 12
    pages = (len(regions) - 1) // per_page + 1
    page = 1
    if pages > 1:
        page = st.number_input(f"Page (of {pages})", 1, pages, 1, key=f"{key}_page_{pages}")
    start = (page - 1) * per_page
    columns = st.columns(4)
    for index, (label, area) in enumerate(regions[start:start + per_page]):
        with columns[index % 4]:
            st.image(region_image(image, labels, label), caption=f"Region {start + index + 1}: {area:,} px",
                     clamp=True, use_container_width=True)


def intensity_page(image):
    st.title("Intensity & filtering")
    gamma_tab, threshold_tab, compare_tab, operations_tab, segmentation_tab = st.tabs([
        "Gamma correction", "Thresholding", "Spatial vs frequency", "Image operations", "Segmentation"
    ])
    with gamma_tab:
        doc_links("gamma", "Gamma correction")
        gamma = st.slider("Gamma", 0.1, 5.0, 1.0, 0.05)
        columns = st.columns(2)
        with columns[0]:
            x = np.linspace(0, 1, 256)
            curve = go.Figure(go.Scatter(x=x, y=x ** gamma, line=dict(color="#0e8e87", width=3)))
            curve.update_layout(title="Intensity transfer curve", xaxis_title="Input intensity", yaxis_title="Output intensity", height=335, margin=dict(l=45, r=20, t=55, b=45))
            st.plotly_chart(curve, use_container_width=True)
        with columns[1]:
            st.plotly_chart(image_plot(image ** gamma, "Gamma-corrected image", limits=(0, 1)), use_container_width=True)
        st.divider()
        st.subheader("Gamma correction theory")
        st.markdown("""
Gamma correction applies a point-wise intensity transform $O = I^{\\gamma}$ after the image is normalized to `[0, 1]`.
It changes relative brightness without changing spatial structure. A gamma below 1 lifts shadows and makes dark pixels
brighter, while gamma above 1 compresses highlights and makes the image darker. The curve shows exactly how each input
intensity maps to an output intensity: points above the diagonal brighten, and points below it darken.

Adjust gamma in small steps and watch the curve and image together. For example, gamma 0.5 is useful for revealing
mid-dark details, while gamma 2.0 emphasizes stronger bright/dark separation.
""")
    with threshold_tab:
        doc_links("threshold", "Thresholding and Otsu segmentation")
        method = st.radio("Threshold method", ["Manual", "Otsu"], horizontal=True)
        threshold = st.slider("Threshold", 0.0, 1.0, 0.5, 0.005) if method == "Manual" else otsu_threshold(image)
        st.caption(f"Threshold: {threshold:.4f}")
        columns = st.columns(2)
        with columns[0]:
            counts, edges = np.histogram(image, bins=128, range=(0, 1))
            hist = go.Figure(go.Bar(x=(edges[:-1] + edges[1:]) / 2, y=counts, marker_color="#0e8e87", name="Pixels"))
            hist.add_vline(x=threshold, line_color="#d75b45", line_width=3)
            hist.update_layout(title="Intensity histogram and threshold", xaxis_title="Intensity", yaxis_title="Pixel count", height=335, margin=dict(l=45, r=20, t=55, b=45))
            st.plotly_chart(hist, use_container_width=True)
        with columns[1]:
            st.plotly_chart(image_plot((image > threshold).astype(float), "Thresholded image", limits=(0, 1)), use_container_width=True)
        st.divider()
        st.subheader("Thresholding theory")
        st.markdown("""
Thresholding converts a grayscale image into a binary decision: pixels on one side of the threshold become foreground,
and pixels on the other side become background. The histogram shows the number of pixels at each intensity, while the
vertical line marks the selected cutoff.

- **Manual** is useful when you know the desired intensity range or want to isolate a specific object.
- **Otsu** automatically chooses a threshold that seeks to minimize within-class variance, or equivalently maximize
  separation between the foreground and background intensity distributions.

Lowering or raising the manual threshold changes which pixels qualify as foreground. Otsu is a good starting point, but
it can be less effective for highly overlapping or strongly biased distributions.
""")
    with compare_tab:
        doc_links("compare", "Spatial convolution and frequency-domain equivalent")
        controls = st.columns(2)
        operation = controls[0].radio("Filter", ["Smooth", "Sharpen"], horizontal=True)
        filter_size = controls[1].select_slider(
            "Filter size",
            options=[3, 5, 7, 9],
            value=3,
            help="Use a larger odd-sized kernel for broader smoothing or edge emphasis.",
        )
        st.caption(f"Both methods use the same {filter_size} × {filter_size} kernel and periodic boundary conditions.")
        spatial, frequency = run_comparison(image, operation, filter_size)
        difference = np.abs(spatial - frequency)
        columns = st.columns(3)
        limits = (float(min(spatial.min(), frequency.min())), float(max(spatial.max(), frequency.max())))
        with columns[0]:
            st.plotly_chart(image_plot(spatial, "Spatial convolution", limits=limits), use_container_width=True)
        with columns[1]:
            st.plotly_chart(image_plot(frequency, "Frequency multiplication", limits=limits), use_container_width=True)
        with columns[2]:
            st.plotly_chart(image_plot(difference, "Absolute pixel difference", "Inferno", "Difference"), use_container_width=True)
        st.caption(f"Maximum absolute difference: {difference.max():.3e}")
        st.divider()
        st.subheader("Spatial and frequency filtering theory")
        st.markdown("""
These views implement the convolution theorem: spatial convolution corresponds to point-wise multiplication in the
frequency domain. **Smooth** uses a local averaging kernel to reduce rapid intensity changes. **Sharpen** emphasizes
edges by subtracting local average information and strengthening local contrast.

- Spatial convolution applies the selected odd-sized kernel directly to each neighborhood.
- Frequency filtering FFT-transforms the image and kernel, then multiplies the spectra and applies the inverse FFT.
- The difference heatmap measures the absolute pixel error between the two implementations. A small value indicates good
  agreement; a larger value can indicate mismatched boundary treatment or numerical effects.

The controls switch both the kernel family and neighborhood size. Use Smooth with a larger kernel to suppress more fine
detail, or use Sharpen with a larger kernel to emphasize broader edge transitions. Very large kernels can also increase
ringing or make the output look less localized. Both methods use periodic boundaries here so their edge behavior is
consistent.
""")
    with operations_tab:
        operation = st.radio("Operation", ["Denoising", "Blurring", "Edge detection", "Geometric transform"], horizontal=True)
        doc_links("operations", *{
            "Denoising": ["Denoising and blur filters", "Added noise models"],
            "Blurring": ["Denoising and blur filters"],
            "Edge detection": ["Edge detection"],
            "Geometric transform": ["Geometric transforms"],
        }[operation])
        if operation == "Denoising":
            noise_controls = st.columns(4)
            noise_type = noise_controls[0].selectbox("Noise type", ["Gaussian", "Salt & pepper", "Speckle", "None"])
            noise_amount = noise_controls[1].slider("Noise strength", 0.01, 0.50, 0.10, 0.01, disabled=noise_type in ("Salt & pepper", "None"))
            noise_probability = noise_controls[2].slider("Salt/pepper probability", 0.01, 0.50, 0.05, 0.01, disabled=noise_type != "Salt & pepper")
            noise_seed = noise_controls[3].number_input("Noise seed", min_value=0, max_value=999999, value=42, step=1)
            st.caption(f"**{noise_type} noise:** {NOTES['noise'][noise_type]}")
            noisy_image = run_noise(image, noise_type, noise_amount, noise_probability, noise_seed)

            controls = st.columns(3)
            method = controls[0].selectbox("Denoising method", ["Gaussian", "Median", "Mean"])
            strength = controls[1].slider("Sigma / strength", 0.1, 5.0, 1.0, 0.1)
            size = controls[2].select_slider("Filter size", options=[3, 5, 7, 9], value=3)
            st.caption(f"**{method} denoising:** {NOTES['denoise'][method]}")
            result = run_denoise(noisy_image, method, strength, size)
            explanation = "Denoising estimates a cleaner pixel value from the noisy copy. Gaussian denoising reduces smooth additive noise, median filtering is strong against isolated impulses, and mean filtering averages nearby pixels. Change the noise type and seed to compare how each method responds."
        elif operation == "Blurring":
            controls = st.columns(3)
            method = controls[0].selectbox("Blur method", ["Gaussian", "Mean", "Median"])
            size = controls[1].select_slider("Filter size", options=[3, 5, 7, 9], value=5)
            sigma = controls[2].slider("Gaussian sigma", 0.1, 5.0, 1.0, 0.1)
            st.caption(f"**{method} blur:** {NOTES['blur'][method]}")
            result = run_blur(image, method, size, sigma)
            explanation = "Blurring attenuates fine spatial detail. Gaussian blur applies a smooth weighted neighborhood, mean blur applies equal weights, and median blur preserves edges better when bright or dark outliers are present."
        elif operation == "Edge detection":
            controls = st.columns(2)
            method = controls[0].selectbox("Edge operator", ["Sobel", "Laplacian", "Canny"])
            size = controls[1].select_slider("Filter size", options=[3, 5, 7, 9], value=3)
            st.caption(f"**{method}:** {NOTES['edge'][method]}")
            result = run_edges(image, method, size)
            explanation = "Edge detection highlights rapid intensity changes. Sobel estimates gradients by direction, Laplacian detects curvature, and Canny adds gradient suppression and hysteresis thresholding to produce cleaner edge maps."
        else:
            controls = st.columns(3)
            transform = controls[0].selectbox("Transform", ["Rotate", "Scale", "Mirror horizontally", "Mirror vertically", "Translate"])
            angle = 0.0
            scale = 1.0
            offset_x = 0
            offset_y = 0
            if transform == "Rotate":
                angle = controls[1].slider("Rotation angle", -180.0, 180.0, 0.0, 1.0)
            elif transform == "Scale":
                scale = controls[1].slider("Scale factor", 0.1, 2.0, 1.0, 0.05)
            elif transform == "Translate":
                offset_x = controls[1].slider("Horizontal offset", -100, 100, 0, 1)
                offset_y = controls[2].slider("Vertical offset", -100, 100, 0, 1)
            st.caption(f"**{transform}:** {NOTES['transform'][transform]}")
            result = run_geometric(image, transform, angle, scale, offset_x, offset_y)
            explanation = "Geometric transforms change pixel coordinates rather than intensity. Rotation and translation use interpolation and fill uncovered areas, scaling zooms around the image center, and mirroring reverses pixels across the vertical or horizontal axis."

        if operation == "Denoising":
            columns = st.columns(3)
            with columns[0]:
                st.plotly_chart(image_plot(image, "Original image"), use_container_width=True)
            with columns[1]:
                st.plotly_chart(image_plot(noisy_image, "Noisy image", limits=(0, 1)), use_container_width=True)
            with columns[2]:
                st.plotly_chart(image_plot(normalize(result), "Denoised image", limits=(0, 1)), use_container_width=True)
        else:
            columns = st.columns(2)
            with columns[0]:
                st.plotly_chart(image_plot(image, "Original image"), use_container_width=True)
            with columns[1]:
                st.plotly_chart(image_plot(normalize(result), f"{operation} result", limits=(0, 1)), use_container_width=True)
        st.divider()
        st.subheader(f"{operation} theory")
        st.markdown(explanation)
    with segmentation_tab:
        method = st.radio("Segmentation method", ["Threshold", "Contours", "Hough transform"], horizontal=True)
        st.caption(NOTES["segmentation"][method])
        if method == "Threshold":
            doc_links("segmentation", "Simple threshold contour segmentation", "Thresholding and Otsu segmentation")
        elif method == "Contours":
            doc_links("segmentation", "Simple threshold contour segmentation")
        if method == "Threshold":
            controls = st.columns(2)
            threshold_method = controls[0].radio("Threshold source", ["Manual", "Otsu"], horizontal=True)
            manual_threshold = controls[1].slider("Threshold", 0.0, 1.0, 0.5, 0.005, key="segmentation_threshold")
            threshold = None if threshold_method == "Otsu" else manual_threshold
            mask, cutoff = run_threshold_segment(image, threshold)
            columns = st.columns(2)
            with columns[0]:
                st.plotly_chart(image_plot(image, "Original image"), use_container_width=True, key="segmentation_original")
            with columns[1]:
                st.plotly_chart(image_plot(mask, "Binary segmentation", "Viridis", "Class", (0, 1)), use_container_width=True, key="segmentation_binary")
            st.caption(f"Selected cutoff: {cutoff:.4f} | foreground pixels: {mask.mean():.1%}")
            show_regions(image, mask, "threshold_regions")
            explanation = "Simple threshold segmentation assigns a pixel to foreground when its normalized intensity is at or above the cutoff. Otsu estimates a cutoff by separating the image histogram into two low-variance classes."
        elif method == "Contours":
            controls = st.columns(2)
            threshold_method = controls[0].radio("Contour threshold", ["Manual", "Otsu"], horizontal=True)
            manual_threshold = controls[1].slider("Threshold", 0.0, 1.0, 0.5, 0.005, key="contour_threshold")
            threshold = None if threshold_method == "Otsu" else manual_threshold
            mask, contours, cutoff = run_find_contours(image, threshold)
            figure = image_plot(image, "Original image with detected contours")
            for contour in contours:
                figure.add_trace(go.Scatter(x=contour[:, 1], y=contour[:, 0], mode="lines", line=dict(color="#ef4d5b", width=2), hoverinfo="skip", showlegend=False, cliponaxis=True))
            height, width = image.shape
            figure.update_xaxes(range=[0, width - 1], autorange=False)
            figure.update_yaxes(range=[height - 1, 0], autorange=False)
            st.plotly_chart(figure, use_container_width=True, key="segmentation_contours")
            st.caption(f"Selected cutoff: {cutoff:.4f} | contours found: {len(contours)}")
            show_regions(image, mask, "contour_regions")
            explanation = "Contours trace boundaries around the foreground regions of the thresholded mask. Increasing or decreasing the threshold changes the connected regions and may merge, split, or remove contours."
        else:
            hough_type = st.radio("Hough feature", ["Lines", "Circles"], horizontal=True)
            st.caption(NOTES["hough"][hough_type])
            doc_links("hough", "Hough line transform" if hough_type == "Lines" else "Hough circle transform")
            if hough_type == "Lines":
                controls = st.columns(2)
                edge_sigma = controls[0].slider("Canny sigma", 0.5, 3.0, 1.0, 0.1, key="hough_line_sigma")
                peak_count = controls[1].slider("Maximum lines", 1, 20, 8, 1, key="hough_line_count")
                edges, _, lines = run_hough_lines(image, edge_sigma, peak_count)
                figure = image_plot(image, "Original image with Hough lines")
                height, width = image.shape
                for x1, y1, x2, y2 in lines:
                    figure.add_trace(go.Scatter(x=[x1, x2], y=[y1, y2], mode="lines", line=dict(color="#ef4d5b", width=2), hoverinfo="skip", showlegend=False, cliponaxis=True))
                height, width = image.shape
                figure.update_xaxes(range=[0, width - 1], autorange=False)
                figure.update_yaxes(range=[height - 1, 0], autorange=False)
                st.plotly_chart(figure, use_container_width=True, key="segmentation_hough_lines")
                st.caption(f"Canny edge feature with {len(lines)} strongest Hough line peaks")
                explanation = "The Hough transform maps edge pixels into a parameter space of line angle and distance from the origin. Peaks in that accumulator represent strong collinear edge groups; a larger peak count accepts weaker lines."
            else:
                controls = st.columns(3)
                radius_min = controls[0].slider("Minimum radius", 3, 100, 10, 1, key="hough_circle_min")
                radius_max = controls[1].slider("Maximum radius", 5, 150, 50, 1, key="hough_circle_max")
                peak_count = controls[2].slider("Maximum circles", 1, 20, 6, 1, key="hough_circle_count")
                radius_max = max(radius_min + 1, radius_max)
                edges, _, circles = run_hough_circles(image, radius_min, radius_max, peak_count)
                figure = image_plot(image, "Original image with Hough circles")
                for cx, cy, radius in circles:
                    theta = np.linspace(0, 2 * np.pi, 120)
                    figure.add_trace(go.Scatter(x=cx + radius * np.cos(theta), y=cy + radius * np.sin(theta), mode="lines", line=dict(color="#ef4d5b", width=2), hoverinfo="skip", showlegend=False, cliponaxis=True))
                height, width = image.shape
                figure.update_xaxes(range=[0, width - 1], autorange=False)
                figure.update_yaxes(range=[height - 1, 0], autorange=False)
                st.plotly_chart(figure, use_container_width=True, key="segmentation_hough_circles")
                st.caption(f"Canny edges with {len(circles)} strongest Hough circle peaks")
                explanation = "Circle Hough detection adds radius to the accumulator dimensions: edge evidence votes for possible circle centers and radii. A narrow radius range is faster and more selective; a wider range is more general but can produce false positives."

        st.divider()
        st.subheader("Segmentation theory")
        st.markdown(explanation)


def documentation_page():
    st.title("Technical documentation")
    st.caption("Theory, formulas, limitations and pseudocode for the methods implemented in this app.")

    selected = st.session_state.get("doc_section")
    if selected:
        st.button(f"← Back to {st.session_state['doc_origin']}", on_click=return_from_documentation)

    # The linked section goes first so it is in view when the page opens.
    documents = sorted(DOCUMENTS, key=lambda document: document[0] != selected)
    for index, (title, text) in enumerate(documents):
        with st.expander(title, expanded=index == 0):
            st.markdown(text)




def main():
    page, preview, image = sidebar_image()
    if page != "Documentation":
        st.session_state.pop("doc_section", None)
    if page == "Fourier filtering":
        fourier_page(preview, image)
    elif page == "Fourier intuition":
        intuition_page()
    elif page == "Documentation":
        documentation_page()
    else:
        intensity_page(image)


if __name__ == "__main__":
    main()