import { Tabs } from 'expo-router';
import { Text } from 'react-native';

const tabs = [
  { name: 'index', title: '러닝', symbol: '↗' },
  { name: 'party', title: '파티', symbol: '✳' },
  { name: 'gear', title: '장비', symbol: '◉' },
];

export default function TabLayout() {
  return (
    <Tabs
      screenOptions={{
        headerShown: false,
        tabBarActiveTintColor: '#315840',
        tabBarInactiveTintColor: '#8b9088',
        tabBarLabelStyle: { fontSize: 10, fontWeight: '700', marginBottom: 4 },
        tabBarStyle: {
          height: 66,
          paddingTop: 8,
          borderTopColor: '#e5e8df',
          backgroundColor: '#fbfcf8',
        },
      }}
    >
      {tabs.map((tab) => (
        <Tabs.Screen
          key={tab.name}
          name={tab.name}
          options={{
            title: tab.title,
            tabBarIcon: ({ color }) => (
              <Text style={{ color, fontSize: 17, fontWeight: '700' }}>{tab.symbol}</Text>
            ),
          }}
        />
      ))}
    </Tabs>
  );
}