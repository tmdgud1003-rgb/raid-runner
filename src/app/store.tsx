import AsyncStorage from '@react-native-async-storage/async-storage';
import { createContext, PropsWithChildren, useContext, useEffect, useState } from 'react';

export type RunRecord = {
  id: string;
  name: string;
  distance: number;
  duration: number;
  date: string;
};

export type Party = {
  id: string;
  name: string;
  boss: string;
  goal: number;
  progress: number;
  members: number;
  days: number;
};

export type Gear = {
  id: string;
  type: string;
  name: string;
  detail: string;
  distance: number;
};

type AppData = { runs: RunRecord[]; parties: Party[]; gear: Gear[] };

const STORAGE_KEY = 'pace-running-app-v1';
const daysAgo = (days: number) => new Date(Date.now() - days * 86400000).toISOString().slice(0, 10);

const initialData: AppData = {
  runs: [
    { id: 'run-1', name: '퇴근 후 한강 러닝', distance: 5.2, duration: 32, date: daysAgo(1) },
    { id: 'run-2', name: '주말 아침 조깅', distance: 7.6, duration: 48, date: daysAgo(3) },
    { id: 'run-3', name: '동네 가볍게 한 바퀴', distance: 3.4, duration: 23, date: daysAgo(5) },
  ],
  parties: [
    { id: 'party-1', name: '설산의 거인', boss: '프로스트 자이언트', goal: 80, progress: 52.4, members: 5, days: 6 },
    { id: 'party-2', name: '숲의 수호자', boss: '고대 트렌트', goal: 45, progress: 31.7, members: 3, days: 12 },
  ],
  gear: [
    { id: 'gear-1', type: '신발', name: '페가수스 41', detail: 'Nike · 로드 러닝', distance: 126.4 },
    { id: 'gear-2', type: '신발', name: '노바블라스트 4', detail: 'ASICS · 데일리 트레이너', distance: 82.1 },
    { id: 'gear-3', type: '워치', name: 'Forerunner 265', detail: 'Garmin · 러닝 워치', distance: 0 },
  ],
};

type AppStore = {
  data: AppData;
  addRun: (run: Omit<RunRecord, 'id'>) => void;
  addParty: (party: Omit<Party, 'id' | 'progress' | 'members' | 'days'>) => void;
  addDistance: (partyId: string, distance: number) => void;
  addGear: (gear: Omit<Gear, 'id'>) => void;
  removeGear: (gearId: string) => void;
};

const StoreContext = createContext<AppStore | null>(null);

export function AppProvider({ children }: PropsWithChildren) {
  const [data, setData] = useState(initialData);
  const [loaded, setLoaded] = useState(false);

  useEffect(() => {
    let active = true;
    AsyncStorage.getItem(STORAGE_KEY)
      .then((saved) => {
        if (active && saved) setData(JSON.parse(saved) as AppData);
      })
      .catch(() => undefined)
      .finally(() => {
        if (active) setLoaded(true);
      });
    return () => { active = false; };
  }, []);

  useEffect(() => {
    if (loaded) void AsyncStorage.setItem(STORAGE_KEY, JSON.stringify(data));
  }, [data, loaded]);

  const value: AppStore = {
    data,
    addRun: (run) => setData((current) => ({
      ...current,
      runs: [{ ...run, id: `run-${Date.now()}` }, ...current.runs],
      gear: current.gear.map((item, index) => index === 0 && item.type === '신발'
        ? { ...item, distance: item.distance + run.distance }
        : item),
    })),
    addParty: (party) => setData((current) => ({
      ...current,
      parties: [{ ...party, id: `party-${Date.now()}`, progress: 0, members: 1, days: 14 }, ...current.parties],
    })),
    addDistance: (partyId, distance) => setData((current) => ({
      ...current,
      parties: current.parties.map((party) => party.id === partyId
        ? { ...party, progress: Math.min(party.goal, party.progress + distance) }
        : party),
    })),
    addGear: (gear) => setData((current) => ({
      ...current,
      gear: [...current.gear, { ...gear, id: `gear-${Date.now()}` }],
    })),
    removeGear: (gearId) => setData((current) => ({
      ...current,
      gear: current.gear.filter((item) => item.id !== gearId),
    })),
  };

  return <StoreContext.Provider value={value}>{children}</StoreContext.Provider>;
}

export function useAppStore() {
  const store = useContext(StoreContext);
  if (!store) throw new Error('useAppStore must be used inside AppProvider');
  return store;
}