import SweepFeesFourSlot

namespace Program.SweepFeesFour
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame compose after keyAfter)
open SweepFeesWire (Slots witnesses)
open SweepFeesRule (Bundle environment counter counters)
open AccountView (dataPtr keyPtr ownerPtr)
open OrderRule (Row)
open BankSlot (Slot)
variable {s t u v w : SvmState} {q : Slots} {rt : StartRule.Runtime} {b : Bundle}
    {p pid : Ptr} {r : Row} {n : Nat}
open BankActiveCounters (Matches)
open SweepFeesFourSlot (headers parts slot)

structure Images (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  pid : Address.Stored s q.pid rt.env.program
  market : Address.Stored s (keyPtr q.m) b.m.raw.account.key
  distinct : [b.c0.raw.account.key,b.c1.raw.account.key,b.c2.raw.account.key,b.c3.raw.account.key].Nodup
  c0 : Slot s q.c0 b.c0.raw b.c0.funds
  c1 : Slot s q.c1 b.c1.raw b.c1.funds
  c2 : Slot s q.c2 b.c2.raw b.c2.funds
  c3 : Slot s q.c3 b.c3.raw b.c3.funds

/-- Only external address responses on reached prefixes are assumed.
The shard, owner, linkage, balances and coverage mask are checked. -/
structure Service (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  first : Matches (environment rt) b.m.raw b.c0.raw s q.m q.c0 q.pid
  second : ∀ i t, Activate.counter q.m q.c0 q.pid s = .ok i t →
    Matches (environment rt) b.m.raw b.c1.raw t q.m q.c1 q.pid
  third : ∀ i j t u, Activate.counter q.m q.c0 q.pid s = .ok i t →
    Activate.counter q.m q.c1 q.pid t = .ok j u →
    Matches (environment rt) b.m.raw b.c2.raw u q.m q.c2 q.pid
  fourth : ∀ i j k t u v, Activate.counter q.m q.c0 q.pid s = .ok i t →
    Activate.counter q.m q.c1 q.pid t = .ok j u → Activate.counter q.m q.c2 q.pid u = .ok k v →
    Matches (environment rt) b.m.raw b.c3.raw v q.m q.c3 q.pid

theorem markers (ok : witnesses q s = .ok () t) :
    s.readU8 q.c0 = ABI.nonDupMarker ∧ s.readU8 q.c1 = ABI.nonDupMarker ∧
    s.readU8 q.c2 = ABI.nonDupMarker ∧ s.readU8 q.c3 = ABI.nonDupMarker := by
  rw [parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,h,_⟩ := ok
  simp only [headers,bind_ok_iff,OwnerContext.one,SweepFeesFourSlot.read] at h
  obtain ⟨_,⟨a,rfl⟩,_,⟨b,rfl⟩,_,⟨c,rfl⟩,d,_⟩ := h
  exact ⟨a.1,b.1,c.1,d.1⟩

variable (im : Images s q rt b)
include im

theorem inspected : headers q s = .ok () t ↔ SweepFeesRule.set rt b ∧ t = s := by
  simp only [headers,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨v,a,w,b',u,c,d⟩
    obtain ⟨one,rfl⟩ := (slot (r:=b.c0) im.c0 im.pid).mp a
    obtain ⟨two,rfl⟩ := (slot (r:=b.c1) im.c1 im.pid).mp b'
    obtain ⟨three,rfl⟩ := (slot (r:=b.c2) im.c2 im.pid).mp c
    obtain ⟨four,rfl⟩ := (slot (r:=b.c3) im.c3 im.pid).mp d
    exact ⟨⟨one,two,three,four⟩,rfl⟩
  · rintro ⟨⟨one,two,three,four⟩,rfl⟩
    exact ⟨_,(slot (r:=b.c0) im.c0 im.pid).mpr ⟨one,rfl⟩,
      _,(slot (r:=b.c1) im.c1 im.pid).mpr ⟨two,rfl⟩,
      _,(slot (r:=b.c2) im.c2 im.pid).mpr ⟨three,rfl⟩,
      (slot (r:=b.c3) im.c3 im.pid).mpr ⟨four,rfl⟩⟩

theorem linked (h : Slot s p r.raw r.funds) (valid : counter rt r)
    (fr : Frame s t n) (room : 104 ≤ t.stackSp.toNat)
    (service : Matches (environment rt) b.m.raw r.raw t q.m p q.pid) :
    ActivateCounterKey.Linked t q.m p q.pid b.m.raw r.raw (environment rt) :=
  ⟨after (h.image im.low valid.2.2.1) fr,valid.2.2.2.1,keyAfter im.market fr,
    keyAfter im.pid fr,service,fun _ => BankCounterFrame.returned room⟩

variable (serv : Service s q rt b) (room : 416 ≤ s.stackSp.toNat)
include serv room

theorem inputs (h : SweepFeesRule.set rt b) :
    ActivateCounters.Linked s q.m q.c0 q.c1 q.c2 q.c3 q.pid (environment rt)
      b.m.raw b.c0.raw b.c1.raw b.c2.raw b.c3.raw := by
  have same : Frame s s 0 := ⟨rfl,fun _ _ => rfl,rfl⟩
  have one := linked im im.c0 h.1 same (by omega) serv.first
  have prev (i : Ptr) (t : SvmState) (a : Activate.counter q.m q.c0 q.pid s = .ok i t) :=
    (ActivateCounter.committed one a).2.2
  have two (i : Ptr) (t : SvmState) (a : Activate.counter q.m q.c0 q.pid s = .ok i t) :=
    linked im im.c1 h.2.1 (prev i t a) (by have := (prev i t a).level;omega) (serv.second i t a)
  have mid (i j : Ptr) (t u : SvmState) (a : Activate.counter q.m q.c0 q.pid s = .ok i t)
      (y : Activate.counter q.m q.c1 q.pid t = .ok j u) :=
    compose (prev i t a) (ActivateCounter.committed (two i t a) y).2.2
  have three (i j : Ptr) (t u : SvmState) (a : Activate.counter q.m q.c0 q.pid s = .ok i t)
      (y : Activate.counter q.m q.c1 q.pid t = .ok j u) :=
    linked im im.c2 h.2.2.1 (mid i j t u a y) (by have := (mid i j t u a y).level;omega)
      (serv.third i j t u a y)
  refine ⟨im.distinct,one,two,three,?_⟩
  intro i j k t u v a y z
  have last := compose (mid i j t u a y) (ActivateCounter.committed (three i j t u a y) z).2.2
  exact linked im im.c3 h.2.2.2 last (by have := last.level;omega) (serv.fourth i j k t u v a y z)

theorem checked :
    FundSpec.Spec s (witnesses q) (counters rt b) (fun t => Frame s t 416) := by
  rw [parts]
  constructor
  · rintro ⟨pre,good⟩
    obtain ⟨t,run⟩ := (ActivateCounters.checked (inputs im serv room pre)).iff.mpr good
    exact ⟨t,(bind_ok_iff ..).mpr ⟨(),s,(inspected im).mpr ⟨pre,rfl⟩,run⟩⟩
  · intro t ok
    rw [bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨u,head,tail⟩ := ok
    obtain ⟨pre,rfl⟩ := (inspected im).mp head
    obtain ⟨good,fr⟩ := ActivateCounters.committed (inputs im serv room pre) tail
    exact ⟨⟨pre,good⟩,fr⟩

end Program.SweepFeesFour
