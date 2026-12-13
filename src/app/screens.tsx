import { useEffect, useState } from 'react';
import { ImageBackground, Modal, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { router } from 'expo-router';
import { Gear, Party, RunRecord, useAppStore } from './store';

const C = {
  ink: '#20271f', muted: '#7d827a', line: '#e4e7df', paper: '#ffffff', canvas: '#f3f4ef',
  green: '#315840', lime: '#d8ef75', orange: '#e67b52', softGreen: '#eaf0e8',
};

function Page({ children }: { children: React.ReactNode }) {
  return <SafeAreaView edges={['top']} style={styles.safe}><ScrollView contentContainerStyle={styles.page} showsVerticalScrollIndicator={false}>{children}</ScrollView></SafeAreaView>;
}

function Header({ eyebrow, title, subtitle }: { eyebrow: string; title: string; subtitle: string }) {
  return <View style={styles.header}><Text style={styles.eyebrow}>{eyebrow}</Text><Text style={styles.pageTitle}>{title}</Text><Text style={styles.subtitle}>{subtitle}</Text></View>;
}

function ActionButton({ label, onPress, secondary = false }: { label: string; onPress: () => void; secondary?: boolean }) {
  return <Pressable onPress={onPress} accessibilityRole="button" style={({ pressed }) => [styles.actionButton, secondary && styles.secondaryButton, pressed && styles.pressed]}><Text style={[styles.actionText, secondary && styles.secondaryText]}>{label}</Text></Pressable>;
}

function SectionTitle({ title, note }: { title: string; note?: string }) {
  return <View style={styles.sectionTitle}><Text style={styles.sectionHeading}>{title}</Text>{note ? <Text style={styles.note}>{note}</Text> : null}</View>;
}

function Field({ label, value, onChangeText, placeholder, keyboardType = 'default' }: {
  label: string; value: string; onChangeText: (value: string) => void; placeholder: string;
  keyboardType?: 'default' | 'decimal-pad' | 'numeric';
}) {
  return <View style={styles.field}><Text style={styles.fieldLabel}>{label}</Text><TextInput value={value} onChangeText={onChangeText} placeholder={placeholder} placeholderTextColor="#a2a79f" keyboardType={keyboardType} style={styles.input} /></View>;
}

function FormModal({ visible, title, children, onClose }: { visible: boolean; title: string; children: React.ReactNode; onClose: () => void }) {
  return <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
    <View style={styles.modalBackdrop}><Pressable style={StyleSheet.absoluteFill} onPress={onClose} accessibilityLabel="닫기" /><View style={styles.modalCard}><View style={styles.modalHeader}><Text style={styles.modalTitle}>{title}</Text><Pressable onPress={onClose} accessibilityRole="button" accessibilityLabel="닫기" style={styles.closeButton}><Text style={styles.closeText}>×</Text></Pressable></View>{children}</View></View>
  </Modal>;
}

const formattedDate = (date: string) => new Date(`${date}T12:00:00`).toLocaleDateString('ko-KR', { month: 'long', day: 'numeric' });
const today = () => new Date().toISOString().slice(0, 10);

export function HomeScreen() {
  const { data, addRun } = useAppStore();
  const [mode, setMode] = useState<'solo' | 'party'>('solo');
  const [running, setRunning] = useState(false);
  const [elapsed, setElapsed] = useState(0);
  const [finishOpen, setFinishOpen] = useState(false);
  const [distance, setDistance] = useState('');
  const [runName, setRunName] = useState('오늘의 러닝');
  useEffect(() => {
    if (!running) return undefined;
    const timer = setInterval(() => setElapsed((seconds) => seconds + 1), 1000);
    return () => clearInterval(timer);
  }, [running]);

  const weekStart = new Date();
  weekStart.setDate(weekStart.getDate() - ((weekStart.getDay() + 6) % 7));
  weekStart.setHours(0, 0, 0, 0);
  const weekRuns = data.runs.filter((run) => new Date(`${run.date}T12:00:00`) >= weekStart);
  const weekDistance = weekRuns.reduce((sum, run) => sum + run.distance, 0);
  const totalDistance = data.runs.reduce((sum, run) => sum + run.distance, 0);
  const maxDistance = Math.max(1, ...data.runs.map((run) => run.distance));
  const timer = `${String(Math.floor(elapsed / 60)).padStart(2, '0')}:${String(elapsed % 60).padStart(2, '0')}`;

  const saveRun = () => {
    const parsedDistance = Number(distance);
    if (!Number.isFinite(parsedDistance) || parsedDistance <= 0) return;
    addRun({ name: runName.trim() || '오늘의 러닝', distance: parsedDistance, duration: Math.max(1, Math.round(elapsed / 60)), date: today() });
    setRunning(false); setElapsed(0); setDistance(''); setRunName('오늘의 러닝'); setFinishOpen(false);
  };

  return <Page>
    <View style={styles.topline}><Text style={styles.wordmark}>PACE <Text style={styles.wordmarkLight}>/ RUN CLUB</Text></Text><Text style={styles.todayText}>{new Date().toLocaleDateString('ko-KR', { month: 'long', day: 'numeric', weekday: 'short' })}</Text></View>
    <Header eyebrow="TUESDAY, LET'S MOVE" title="오늘도 가볍게, 한 걸음." subtitle="나만의 페이스로 달리거나, 파티와 함께 보스를 공략해요." />
    <View style={styles.modeSwitch}>
      <Pressable onPress={() => setMode('solo')} style={[styles.modeButton, mode === 'solo' && styles.modeSelected]}><Text style={[styles.modeText, mode === 'solo' && styles.modeTextSelected]}>개인 러닝</Text></Pressable>
      <Pressable onPress={() => setMode('party')} style={[styles.modeButton, mode === 'party' && styles.modeSelected]}><Text style={[styles.modeText, mode === 'party' && styles.modeTextSelected]}>파티 러닝</Text></Pressable>
    </View>
    {mode === 'solo' ? <>
      <ImageBackground source={{ uri: 'https://images.unsplash.com/photo-1552674605-db6ffd4facb5?auto=format&fit=crop&w=1200&q=85' }} style={styles.runHero} imageStyle={styles.runHeroImage}>
        <View style={styles.heroShade}><Text style={styles.heroTag}>{running ? 'RUNNING NOW' : 'YOUR OWN PACE'}</Text><Text style={styles.heroTitle}>{running ? '지금 페이스를 이어가요.' : '몸이 기억하는 만큼,\n천천히 시작해요.'}</Text><Text style={styles.heroCopy}>{running ? '달리는 시간은 자동으로 기록돼요.' : '거리만 입력하면 오늘의 기록이 완성돼요.'}</Text>
          {running ? <Text style={styles.timer}>{timer}</Text> : null}
          <View style={styles.heroActions}><ActionButton label={running ? 'Ⅱ  일시정지' : elapsed > 0 ? '▶  이어 달리기' : '▶  러닝 시작'} onPress={() => setRunning((value) => !value)} />{elapsed > 0 && !running ? <ActionButton label="기록 마치기" secondary onPress={() => setFinishOpen(true)} /> : null}</View>
        </View>
      </ImageBackground>
      <View style={styles.statsRow}><Stat label="이번 주 거리" value={weekDistance.toFixed(1)} unit="km" /><Stat label="이번 달 러닝" value={String(data.runs.length)} unit="회" /><Stat label="최장 거리" value={maxDistance.toFixed(1)} unit="km" /></View>
      <View style={styles.panel}><SectionTitle title="최근 러닝" note={`${totalDistance.toFixed(1)} km 누적`} />{data.runs.slice(0, 3).map((run) => <RunRow key={run.id} run={run} />)}</View>
      <FormModal visible={finishOpen} title="러닝 기록 저장" onClose={() => setFinishOpen(false)}>
        <Field label="러닝 이름" value={runName} onChangeText={setRunName} placeholder="오늘의 러닝" />
        <Field label="달린 거리 (km)" value={distance} onChangeText={setDistance} placeholder="예: 5.0" keyboardType="decimal-pad" />
        <Text style={styles.modalHint}>기록 시간 {Math.max(1, Math.round(elapsed / 60))}분</Text>
        <ActionButton label="기록 저장" onPress={saveRun} />
      </FormModal>
    </> : <>
      <View style={styles.partyModeCard}><Text style={styles.heroTag}>PARTY RAID</Text><Text style={styles.partyModeTitle}>파티원과 보스 거리를 채워요.</Text><Text style={styles.partyModeCopy}>각자의 러닝이 모이면 보스 체력이 줄어들어요.</Text><ActionButton label="파티 레이드 보기 →" onPress={() => router.navigate('/(tabs)/party')} /></View>
      <View style={styles.panel}><SectionTitle title="진행 중인 파티" />{data.parties.slice(0, 2).map((party) => <PartySummary key={party.id} party={party} />)}</View>
    </>}
  </Page>;
}

function Stat({ label, value, unit }: { label: string; value: string; unit: string }) {
  return <View style={styles.stat}><Text style={styles.statLabel}>{label}</Text><Text style={styles.statValue}>{value}<Text style={styles.statUnit}> {unit}</Text></Text></View>;
}

function RunRow({ run }: { run: RunRecord }) {
  return <View style={styles.runRow}><View style={styles.runDot} /><View style={styles.runInfo}><Text style={styles.runName}>{run.name}</Text><Text style={styles.runMeta}>{formattedDate(run.date)} · {run.duration}분</Text></View><Text style={styles.runDistance}>{run.distance.toFixed(1)} <Text style={styles.runUnit}>km</Text></Text></View>;
}

function PartySummary({ party }: { party: Party }) {
  const percent = Math.min(100, Math.round(party.progress / party.goal * 100));
  return <View style={styles.summaryItem}><View style={styles.summaryTop}><Text style={styles.runName}>{party.name}</Text><Text style={styles.runMeta}>{party.progress.toFixed(1)} / {party.goal} km</Text></View><View style={styles.progressTrack}><View style={[styles.progressFill, { width: `${percent}%` }]} /></View></View>;
}

export function PartyScreen() {
  const { data, addParty, addDistance } = useAppStore();
  const [createOpen, setCreateOpen] = useState(false);
  const [name, setName] = useState('');
  const [boss, setBoss] = useState('');
  const [goal, setGoal] = useState('');
  const [contributions, setContributions] = useState<Record<string, string>>({});

  const submitParty = () => {
    const parsedGoal = Number(goal);
    if (!name.trim() || !boss.trim() || !Number.isFinite(parsedGoal) || parsedGoal <= 0) return;
    addParty({ name: name.trim(), boss: boss.trim(), goal: parsedGoal });
    setName(''); setBoss(''); setGoal(''); setCreateOpen(false);
  };

  const contribute = (partyId: string) => {
    const distance = Number(contributions[partyId]);
    if (!Number.isFinite(distance) || distance <= 0) return;
    addDistance(partyId, distance);
    setContributions((current) => ({ ...current, [partyId]: '' }));
  };

  return <Page>
    <View style={styles.topline}><Text style={styles.wordmark}>PACE <Text style={styles.wordmarkLight}>/ PARTY</Text></Text><Text style={styles.todayText}>함께 달리기</Text></View>
    <Header eyebrow="RUN TOGETHER" title="파티 레이드" subtitle="보스 목표 거리를 향해 파티원들의 러닝을 모아보세요." />
    <View style={styles.raidBanner}><Text style={styles.heroTag}>PARTY RAID</Text><Text style={styles.bannerTitle}>한 사람의 기록이, 모두의 진척도로.</Text><Text style={styles.bannerCopy}>달린 거리를 보스에게 기여하고 함께 목표를 달성해요.</Text></View>
    <View style={styles.sectionTitle}><Text style={styles.sectionHeading}>우리의 레이드</Text><Pressable onPress={() => setCreateOpen(true)} accessibilityRole="button" style={styles.createSmall}><Text style={styles.createSmallText}>＋ 새 파티</Text></Pressable></View>
    {data.parties.length ? data.parties.map((party) => <RaidCard key={party.id} party={party} value={contributions[party.id] || ''} onChange={(value) => setContributions((current) => ({ ...current, [party.id]: value }))} onContribute={() => contribute(party.id)} />) : <View style={styles.emptyPanel}><Text style={styles.emptyTitle}>아직 파티가 없어요</Text><Text style={styles.note}>새 파티를 만들어 함께 달려보세요.</Text></View>}
    <FormModal visible={createOpen} title="새 파티 만들기" onClose={() => setCreateOpen(false)}>
      <Field label="파티 이름" value={name} onChangeText={setName} placeholder="예: 주말 한강 원정대" />
      <Field label="보스 이름" value={boss} onChangeText={setBoss} placeholder="예: 붉은 용" />
      <Field label="보스 목표 거리 (km)" value={goal} onChangeText={setGoal} placeholder="예: 50" keyboardType="numeric" />
      <ActionButton label="파티 생성" onPress={submitParty} />
    </FormModal>
  </Page>;
}

function RaidCard({ party, value, onChange, onContribute }: { party: Party; value: string; onChange: (value: string) => void; onContribute: () => void }) {
  const percent = Math.min(100, Math.round(party.progress / party.goal * 100));
  return <View style={styles.raidCard}><View style={styles.raidTitleRow}><View style={styles.raidTitleBlock}><Text style={styles.raidName}>{party.name}</Text><Text style={styles.raidMeta}>BOSS · {party.boss}  /  D-{party.days}</Text></View><Text style={styles.raidBadge}>{percent === 100 ? '토벌 완료' : '진행 중'}</Text></View>
    <View style={styles.raidProgressText}><Text style={styles.note}>보스 체력 <Text style={styles.health}>{100 - percent}%</Text></Text><Text style={styles.distanceText}>{party.progress.toFixed(1)} / {party.goal} km</Text></View>
    <View accessibilityRole="progressbar" accessibilityValue={{ min: 0, max: 100, now: percent }} style={styles.progressTrack}><View style={[styles.progressFill, { width: `${percent}%` }]} /></View>
    <View style={styles.memberRow}><Text style={styles.memberCount}>●  {party.members}명 참여</Text><View style={styles.contributeRow}><TextInput value={value} onChangeText={onChange} placeholder="km" keyboardType="decimal-pad" accessibilityLabel={`${party.name} 기여 거리`} style={styles.contributeInput} /><Pressable onPress={onContribute} accessibilityRole="button" style={styles.contributeButton}><Text style={styles.contributeText}>거리 기여</Text></Pressable></View></View>
  </View>;
}

export function GearScreen() {
  const { data, addGear, removeGear } = useAppStore();
  const [createOpen, setCreateOpen] = useState(false);
  const [type, setType] = useState('신발');
  const [name, setName] = useState('');
  const [detail, setDetail] = useState('');
  const [distance, setDistance] = useState('0');
  const types = ['신발', '워치', '의류', '기타'];
  const symbols: Record<string, string> = { 신발: '⌁', 워치: '◷', 의류: '▤', 기타: '◇' };

  const submitGear = () => {
    if (!name.trim()) return;
    addGear({ type, name: name.trim(), detail: detail.trim() || type, distance: Number(distance) || 0 });
    setName(''); setDetail(''); setDistance('0'); setCreateOpen(false);
  };

  return <Page>
    <View style={styles.topline}><Text style={styles.wordmark}>PACE <Text style={styles.wordmarkLight}>/ KIT</Text></Text><Text style={styles.todayText}>{data.gear.length}개 장비</Text></View>
    <Header eyebrow="YOUR RUNNING KIT" title="내 러닝 장비" subtitle="장비별 누적 거리를 관리하고 교체 시기를 확인해요." />
    <ActionButton label="＋  장비 등록" onPress={() => setCreateOpen(true)} />
    <View style={styles.gearList}>{data.gear.length ? data.gear.map((gear) => <GearCard key={gear.id} gear={gear} symbol={symbols[gear.type] || symbols['기타']} onRemove={() => removeGear(gear.id)} />) : <View style={styles.emptyPanel}><Text style={styles.emptyTitle}>등록된 장비가 없어요</Text><Text style={styles.note}>사용하는 러닝 장비를 추가해보세요.</Text></View>}</View>
    <FormModal visible={createOpen} title="러닝 장비 등록" onClose={() => setCreateOpen(false)}>
      <Text style={styles.fieldLabel}>장비 종류</Text><View style={styles.typeChoices}>{types.map((item) => <Pressable key={item} onPress={() => setType(item)} style={[styles.typeChoice, item === type && styles.typeChoiceActive]}><Text style={[styles.typeChoiceText, item === type && styles.typeChoiceTextActive]}>{item}</Text></Pressable>)}</View>
      <Field label="제품 이름" value={name} onChangeText={setName} placeholder="예: 페가수스 41" />
      <Field label="브랜드 / 메모" value={detail} onChangeText={setDetail} placeholder="예: Nike · 로드 러닝" />
      <Field label="누적 사용 거리 (km)" value={distance} onChangeText={setDistance} placeholder="0" keyboardType="decimal-pad" />
      <ActionButton label="장비 저장" onPress={submitGear} />
    </FormModal>
  </Page>;
}

function GearCard({ gear, symbol, onRemove }: { gear: Gear; symbol: string; onRemove: () => void }) {
  return <View style={styles.gearCard}><View style={styles.gearTop}><View style={styles.gearSymbol}><Text style={styles.gearSymbolText}>{symbol}</Text></View><Pressable onPress={onRemove} accessibilityRole="button" accessibilityLabel={`${gear.name} 삭제`} style={styles.removeButton}><Text style={styles.removeText}>×</Text></Pressable></View><Text style={styles.gearName}>{gear.name}</Text><Text style={styles.gearDetail}>{gear.detail}</Text><View style={styles.gearDistance}><Text style={styles.note}>누적 사용 거리</Text><Text style={styles.gearDistanceValue}>{gear.distance.toFixed(1)} km</Text></View></View>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: C.canvas },
  page: { paddingHorizontal: 20, paddingTop: 12, paddingBottom: 28 },
  topline: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 28 },
  wordmark: { color: C.green, fontSize: 14, fontWeight: '800', letterSpacing: 1.2 },
  wordmarkLight: { color: C.muted, fontSize: 10, fontWeight: '600', letterSpacing: 0.6 },
  todayText: { color: C.muted, fontSize: 10 },
  header: { marginBottom: 18 },
  eyebrow: { marginBottom: 7, color: C.green, fontSize: 9, fontWeight: '800', letterSpacing: 1.5 },
  pageTitle: { color: C.ink, fontSize: 26, fontWeight: '800', lineHeight: 34 },
  subtitle: { marginTop: 7, color: C.muted, fontSize: 11, lineHeight: 18 },
  modeSwitch: { flexDirection: 'row', alignSelf: 'flex-start', gap: 4, padding: 4, marginBottom: 14, borderRadius: 8, backgroundColor: '#e8ebe4' },
  modeButton: { paddingVertical: 9, paddingHorizontal: 15, borderRadius: 5 },
  modeSelected: { backgroundColor: C.paper },
  modeText: { color: C.muted, fontSize: 10, fontWeight: '700' },
  modeTextSelected: { color: C.ink },
  runHero: { minHeight: 270, justifyContent: 'flex-end', overflow: 'hidden', borderRadius: 10, backgroundColor: '#344a3c' },
  runHeroImage: { borderRadius: 10 },
  heroShade: { minHeight: 270, justifyContent: 'flex-end', padding: 20, backgroundColor: '#14231db0' },
  heroTag: { marginBottom: 8, color: C.lime, fontSize: 9, fontWeight: '800', letterSpacing: 1.4 },
  heroTitle: { color: '#fff', fontSize: 23, fontWeight: '800', lineHeight: 31 },
  heroCopy: { marginTop: 7, color: '#e1e6e1', fontSize: 10, lineHeight: 16 },
  timer: { marginTop: 12, color: C.lime, fontSize: 31, fontWeight: '700', fontVariant: ['tabular-nums'] },
  heroActions: { flexDirection: 'row', flexWrap: 'wrap', gap: 8, marginTop: 15 },
  actionButton: { minHeight: 42, justifyContent: 'center', alignItems: 'center', paddingHorizontal: 15, borderRadius: 6, backgroundColor: C.green },
  actionText: { color: '#fff', fontSize: 11, fontWeight: '700' },
  secondaryButton: { borderWidth: 1, borderColor: '#ffffff66', backgroundColor: '#ffffff15' },
  secondaryText: { color: '#fff' },
  pressed: { opacity: 0.78 },
  statsRow: { flexDirection: 'row', marginTop: 13, marginBottom: 22, borderWidth: 1, borderColor: C.line, borderRadius: 8, backgroundColor: C.paper },
  stat: { flex: 1, paddingVertical: 14, paddingHorizontal: 9 },
  statLabel: { marginBottom: 7, color: C.muted, fontSize: 9 },
  statValue: { color: C.ink, fontSize: 19, fontWeight: '700' },
  statUnit: { color: C.muted, fontSize: 9, fontWeight: '500' },
  panel: { padding: 16, marginTop: 15, borderWidth: 1, borderColor: C.line, borderRadius: 9, backgroundColor: C.paper },
  sectionTitle: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginTop: 22, marginBottom: 11 },
  sectionHeading: { color: C.ink, fontSize: 13, fontWeight: '800' },
  note: { color: C.muted, fontSize: 9 },
  runRow: { minHeight: 57, flexDirection: 'row', alignItems: 'center', gap: 10, borderTopWidth: 1, borderTopColor: '#eff0ec' },
  runDot: { width: 7, height: 7, borderRadius: 4, backgroundColor: C.orange },
  runInfo: { flex: 1 },
  runName: { color: C.ink, fontSize: 10, fontWeight: '700' },
  runMeta: { marginTop: 4, color: C.muted, fontSize: 9 },
  runDistance: { color: C.ink, fontSize: 12, fontWeight: '800' },
  runUnit: { color: C.muted, fontSize: 9, fontWeight: '500' },
  partyModeCard: { padding: 20, borderRadius: 9, backgroundColor: C.green },
  partyModeTitle: { marginBottom: 6, color: '#fff', fontSize: 20, fontWeight: '800', lineHeight: 28 },
  partyModeCopy: { marginBottom: 16, color: '#d4dfd4', fontSize: 10 },
  summaryItem: { marginTop: 13 },
  summaryTop: { flexDirection: 'row', justifyContent: 'space-between', marginBottom: 7 },
  progressTrack: { height: 7, overflow: 'hidden', borderRadius: 4, backgroundColor: '#e9ece5' },
  progressFill: { height: '100%', borderRadius: 4, backgroundColor: C.orange },
  raidBanner: { padding: 20, marginTop: 3, borderRadius: 9, backgroundColor: C.green },
  bannerTitle: { color: '#fff', fontSize: 18, fontWeight: '800', lineHeight: 25 },
  bannerCopy: { marginTop: 7, color: '#d1ddd2', fontSize: 10, lineHeight: 16 },
  createSmall: { paddingVertical: 8, paddingHorizontal: 11, borderRadius: 5, backgroundColor: C.softGreen },
  createSmallText: { color: C.green, fontSize: 10, fontWeight: '800' },
  raidCard: { padding: 16, marginBottom: 11, borderWidth: 1, borderColor: C.line, borderRadius: 9, backgroundColor: C.paper },
  raidTitleRow: { flexDirection: 'row', justifyContent: 'space-between', gap: 10 },
  raidTitleBlock: { flex: 1 },
  raidName: { color: C.ink, fontSize: 13, fontWeight: '800' },
  raidMeta: { marginTop: 5, color: C.muted, fontSize: 9 },
  raidBadge: { overflow: 'hidden', paddingVertical: 5, paddingHorizontal: 7, borderRadius: 4, backgroundColor: C.softGreen, color: C.green, fontSize: 8, fontWeight: '800' },
  raidProgressText: { flexDirection: 'row', justifyContent: 'space-between', marginTop: 16, marginBottom: 8 },
  health: { color: C.ink, fontWeight: '800' },
  distanceText: { color: C.ink, fontSize: 10, fontWeight: '700' },
  memberRow: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', gap: 8, marginTop: 14 },
  memberCount: { color: C.muted, fontSize: 9, fontWeight: '700' },
  contributeRow: { flexDirection: 'row', gap: 6 },
  contributeInput: { width: 58, height: 34, paddingHorizontal: 9, borderWidth: 1, borderColor: C.line, borderRadius: 5, color: C.ink, fontSize: 10 },
  contributeButton: { justifyContent: 'center', paddingHorizontal: 11, borderRadius: 5, backgroundColor: C.green },
  contributeText: { color: '#fff', fontSize: 9, fontWeight: '700' },
  emptyPanel: { alignItems: 'center', padding: 26, borderWidth: 1, borderColor: C.line, borderRadius: 8, backgroundColor: C.paper },
  emptyTitle: { marginBottom: 6, color: C.ink, fontSize: 12, fontWeight: '700' },
  gearList: { gap: 10, marginTop: 16 },
  gearCard: { padding: 15, borderWidth: 1, borderColor: C.line, borderRadius: 8, backgroundColor: C.paper },
  gearTop: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  gearSymbol: { width: 38, height: 38, justifyContent: 'center', alignItems: 'center', borderRadius: 8, backgroundColor: C.softGreen },
  gearSymbolText: { color: C.green, fontSize: 18, fontWeight: '700' },
  removeButton: { width: 32, height: 32, justifyContent: 'center', alignItems: 'center' },
  removeText: { color: C.muted, fontSize: 19 },
  gearName: { marginTop: 13, color: C.ink, fontSize: 12, fontWeight: '800' },
  gearDetail: { marginTop: 4, color: C.muted, fontSize: 9 },
  gearDistance: { flexDirection: 'row', justifyContent: 'space-between', marginTop: 14, paddingTop: 11, borderTopWidth: 1, borderTopColor: '#eff0ec' },
  gearDistanceValue: { color: C.ink, fontSize: 10, fontWeight: '800' },
  modalBackdrop: { flex: 1, justifyContent: 'flex-end', backgroundColor: '#17221db8' },
  modalCard: { padding: 21, paddingBottom: 30, borderTopLeftRadius: 14, borderTopRightRadius: 14, backgroundColor: C.paper },
  modalHeader: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 17 },
  modalTitle: { color: C.ink, fontSize: 16, fontWeight: '800' },
  closeButton: { width: 30, height: 30, justifyContent: 'center', alignItems: 'center', borderRadius: 16, backgroundColor: C.canvas },
  closeText: { color: C.ink, fontSize: 19 },
  field: { marginBottom: 12 },
  fieldLabel: { marginBottom: 6, color: '#575e56', fontSize: 10, fontWeight: '700' },
  input: { height: 42, paddingHorizontal: 11, borderWidth: 1, borderColor: C.line, borderRadius: 5, color: C.ink, fontSize: 11 },
  modalHint: { marginBottom: 14, color: C.muted, fontSize: 10 },
  typeChoices: { flexDirection: 'row', gap: 7, marginBottom: 14 },
  typeChoice: { paddingVertical: 8, paddingHorizontal: 12, borderWidth: 1, borderColor: C.line, borderRadius: 5 },
  typeChoiceActive: { borderColor: C.green, backgroundColor: C.softGreen },
  typeChoiceText: { color: C.muted, fontSize: 10 },
  typeChoiceTextActive: { color: C.green, fontWeight: '800' },
});