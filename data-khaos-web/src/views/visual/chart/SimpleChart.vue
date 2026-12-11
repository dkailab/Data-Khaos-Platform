<script setup lang="ts">
import { computed } from 'vue'

/**
 * 轻量 SVG 图表：柱状 / 折线 / 饼图（不引入额外依赖）。
 * 约定：第一列为维度，第二列为指标；更多列只取前两列。
 */
const props = defineProps<{
  type: 'BAR' | 'LINE' | 'AREA' | 'PIE' | 'SCATTER' | 'GAUGE' | 'TREEMAP' | 'NUMBER'
  columns: string[]
  rows: Record<string, unknown>[]
}>()

const W = 560
const H = 280
const PAD = 40

interface Point { label: string; value: number }

const points = computed<Point[]>(() => {
  return props.rows.slice(0, 40).map((row) => {
    const values = Object.values(row)
    return {
      label: String(values[0] ?? '-'),
      value: Number(values[1] ?? 0) || 0,
    }
  })
})

const max = computed(() => Math.max(1, ...points.value.map((p) => Math.abs(p.value))))
const min = computed(() => Math.min(0, ...points.value.map((p) => p.value)))
const range = computed(() => max.value - min.value)

function x(i: number): number {
  return PAD + (i * (W - PAD * 2)) / Math.max(1, points.value.length - 1)
}
function y(v: number): number {
  return PAD + (1 - (v - min.value) / range.value) * (H - PAD * 2)
}

const barWidth = computed(() => (W - PAD * 2) / Math.max(1, points.value.length) * 0.6)
const linePath = computed(() =>
  points.value.map((p, i) => `${i === 0 ? 'M' : 'L'} ${x(i)} ${y(p.value)}`).join(' ')
)

const palette = ['#5b8ff9', '#61ddaa', '#f6bd16', '#7262fd', '#78d3f8', '#9661bc']
const pie = computed(() => {
  const total = points.value.reduce((sum, p) => sum + Math.abs(p.value), 0) || 1
  let angle = -Math.PI / 2
  return points.value.map((p, i) => {
    const sweep = (Math.abs(p.value) / total) * Math.PI * 2
    const path = describeArc(W / 2, H / 2, Math.min(W, H) / 2 - 10, angle, angle + sweep)
    angle += sweep
    return { path, color: palette[i % palette.length], label: p.label }
  })
})

function describeArc(cx: number, cy: number, r: number, a0: number, a1: number): string {
  const p0 = [cx + r * Math.cos(a0), cy + r * Math.sin(a0)]
  const p1 = [cx + r * Math.cos(a1), cy + r * Math.sin(a1)]
  const large = a1 - a0 > Math.PI ? 1 : 0
  return `M ${cx} ${cy} L ${p0[0]} ${p0[1]} A ${r} ${r} 0 ${large} 1 ${p1[0]} ${p1[1]} Z`
}
</script>

<template>
  <svg v-if="type === 'PIE'" :viewBox="`0 0 ${W} ${H}`" class="simple-chart" role="img">
    <path v-for="(slice, i) in pie" :key="i" :d="slice.path" :fill="slice.color" stroke="#fff" />
    <text v-for="(slice, i) in pie.slice(0, 12)" :key="'t' + i"
      :x="W - 8" :y="PAD + i * 16" text-anchor="end" font-size="11">
      {{ slice.label }}
    </text>
  </svg>

  <svg v-else :viewBox="`0 0 ${W} ${H}`" class="simple-chart" role="img">
    <line :x1="PAD" :y1="H - PAD" :x2="W - PAD" :y2="H - PAD" stroke="#e5e6eb" />
    <line :x1="PAD" :y1="PAD" :x2="PAD" :y2="H - PAD" stroke="#e5e6eb" />

    <g v-if="type === 'BAR'">
      <rect v-for="(p, i) in points" :key="i"
        :x="x(i) - barWidth / 2" :y="y(Math.max(min, 0))"
        :width="barWidth" :height="Math.abs(y(p.value) - y(Math.max(min, 0)))"
        :fill="palette[i % palette.length]" />
    </g>
    <g v-else-if="type === 'LINE' || type === 'AREA' || type === 'SCATTER' || type === 'GAUGE' || type === 'TREEMAP' || type === 'NUMBER'">
      <path :d="linePath" fill="none" stroke="#5b8ff9" stroke-width="2" />
      <circle v-for="(p, i) in points" :key="i" :cx="x(i)" :cy="y(p.value)" r="3" fill="#5b8ff9" />
    </g>

    <text v-for="(p, i) in points.slice(0, 12)" :key="'l' + i"
      :x="x(i)" :y="H - PAD + 14" text-anchor="middle" font-size="11">{{ p.label }}</text>
    <text :x="8" :y="y(max)" font-size="11">{{ max }}</text>
    <text :x="8" :y="y(min)" font-size="11">{{ min }}</text>
  </svg>
</template>

<style scoped>
.simple-chart { width: 100%; height: auto; background: #fff; border-radius: 8px; }
</style>
