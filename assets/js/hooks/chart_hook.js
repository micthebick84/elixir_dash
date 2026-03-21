import Chart from "chart.js/auto"

const ChartHook = {
  mounted() {
    const ctx = this.el.getContext("2d")

    this.chart = new Chart(ctx, {
      type: "line",
      data: {
        labels: [],
        datasets: [
          {
            label: "CPU",
            data: [],
            borderColor: "#ff6b6b",
            borderWidth: 2,
            fill: false,
            tension: 0.3,
            pointRadius: 0,
          },
          {
            label: "Memory",
            data: [],
            borderColor: "#ffd43b",
            borderWidth: 2,
            borderDash: [4, 4],
            fill: false,
            tension: 0.3,
            pointRadius: 0,
          },
        ],
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        animation: { duration: 300 },
        scales: {
          x: {
            ticks: { color: "#8b8fa3", maxTicksLimit: 10 },
            grid: { color: "#2a2b4a" },
          },
          y: {
            min: 0,
            max: 100,
            ticks: { color: "#8b8fa3", callback: (v) => v + "%" },
            grid: { color: "#2a2b4a" },
          },
        },
        plugins: {
          legend: { labels: { color: "#ccc" } },
        },
      },
    })

    this.handleEvent("chart_update", ({ cpu, memory, timestamp }) => {
      const labels = this.chart.data.labels
      labels.push(timestamp)
      if (labels.length > 60) labels.shift()

      const cpuData = this.chart.data.datasets[0].data
      cpuData.push(cpu)
      if (cpuData.length > 60) cpuData.shift()

      const memData = this.chart.data.datasets[1].data
      memData.push(memory)
      if (memData.length > 60) memData.shift()

      this.chart.update("none")
    })
  },

  destroyed() {
    if (this.chart) this.chart.destroy()
  },
}

export default ChartHook
