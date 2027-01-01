import FlatDefaultEligibility
import FlatDefaultBudget

namespace Program.FlatDefaultOffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high deficit)
open FlatDefaultBudget (grossWord)
open FlatDefaultEligibility (identityChecked emptyChecked validChecked memberChecked currentChecked)
open AdlPermitLive (Clock start stamp readClock)
open SweepFeesEligible (load requireStep)
open GovernInput (Frame)
variable {slot : Ptr}

def move (q : Slots) (n r : Ptr) :=
  FlatDefault.movement q.d q.m q.i q.mint q.a q.v q.x q.w q.tok n r

def tests (q : Slots) (n r lo hi total : Ptr) : SolanaM Unit := do
  FlatDefault.room (dataPtr q.i) (dataPtr q.j) n r lo hi
  FlatDefault.counters (dataPtr q.ma) (dataPtr q.r) (dataPtr q.l) (dataPtr q.pool) total (n-r)

def write (q : Slots) (n r lo hi gross rem : Ptr) : SolanaM Unit := do
  FlatDefault.charge (dataPtr q.j) (← loadU64 (dataPtr q.risk) 197) gross rem
  FlatDefault.totals (dataPtr q.j) n r lo hi
  FlatDefault.adjust (dataPtr q.i) (dataPtr q.l) (n-r)
  FlatDefault.clear (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.r)
  FlatDefault.available (dataPtr q.pool) lo hi

def emit (q : Slots) (n r lo hi : Ptr) :=
  FlatDefault.event q.d q.m q.risk q.ip q.r q.i q.v q.w q.pool q.j n r lo hi

def close (q : Slots) (n r lo hi total gross rem : Ptr) : SolanaM Unit := do
  move q n r
  tests q n r lo hi total
  write q n r lo hi gross rem
  emit q n r lo hi

def plan (q : Slots) (lo hi : Ptr) : SolanaM Unit := do
  SolanaM.require (deficit lo hi) 6033
  let total ← FlatDefaultPlan.backing (dataPtr q.l) (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w)
  SolanaM.require (FlatDefaultPlan.limited lo hi) 6037
  let n := FlatDefaultPlan.draw lo hi
  let gross ← FlatDefaultPlan.budget (dataPtr q.risk) (dataPtr q.i) (dataPtr q.v) (dataPtr q.j) n
  FlatDefaultPlan.capacity (dataPtr q.pool) (dataPtr q.j) (dataPtr q.w) n
  let remainder := FlatDefaultPlan.owed lo hi (← loadU64 (dataPtr q.j) 132)
  close q n (remainder / FlatDefaultPlan.scale) lo hi total gross (remainder % FlatDefaultPlan.scale)

def check (q : Slots) (x a y d : Ptr) : SolanaM Unit := do
  FlatDefaultPlan.valid x a y d
  FlatDefaultPlan.member (dataPtr q.layout) (dataPtr q.r)
  FlatDefaultPlan.current (dataPtr q.st) (dataPtr q.risk)
  plan q (FlatDefaultPlan.loFace x y) (FlatDefaultPlan.hiFace x a y d)

theorem parts : FlatDefaultWire.run q = (do
    FlatDefaultPlan.identity (dataPtr q.risk) (dataPtr q.ip) (dataPtr q.r) q.ix
    FlatDefaultPlan.empty (dataPtr q.ip)
    let x ← loadU64 (dataPtr q.ip) 97
    let a ← loadU64 (dataPtr q.ip) 105
    let y ← loadU64 (dataPtr q.ip) 113
    let d ← loadU64 (dataPtr q.ip) 121
    check q x a y d : SolanaM Unit) := by
  simp only [FlatDefaultWire.run,FlatDefault.settle,check,plan,close,tests,write,GovernRole.assoc]
  rfl

theorem checked (im : Data s q msg b) (w : Width b) (sel : selected msg)
    (clock : Clock s rt slot) (room : 40 < s.stackSp.toNat) :
    FlatDefaultWire.run q s = .ok () t ↔
      flat rt slot msg b ∧ plan q (low b) (high b) (stamp s) = .ok () t := by
  have a97 : s.readU64 (dataPtr q.ip+97) = word b.ip.raw 97 :=
    OwnerRead.wordAt im.ip.bytes 97 (by have := w.ip;omega)
  have a105 : s.readU64 (dataPtr q.ip+105) = word b.ip.raw 105 :=
    OwnerRead.wordAt im.ip.bytes 105 (by have := w.ip;omega)
  have a113 : s.readU64 (dataPtr q.ip+113) = word b.ip.raw 113 :=
    OwnerRead.wordAt im.ip.bytes 113 (by have := w.ip;omega)
  have a121 : s.readU64 (dataPtr q.ip+121) = word b.ip.raw 121 :=
    OwnerRead.wordAt im.ip.bytes 121 (by have := w.ip;omega)
  rw [parts]
  have both {α : SolanaM Unit} {β : Unit → SolanaM Unit} {P : Prop}
      (eq : ∀ t, α s = .ok () t ↔ P ∧ t = s) :
      (α >>= β) s = .ok () t ↔ P ∧ β () s = .ok () t := by
    simp only [bind_ok_iff,OwnerContext.one,eq,and_assoc,exists_and_left,exists_eq_left]
  rw [both (fun _ => identityChecked im w sel),both (fun _ => emptyChecked im w),
    load,a97,load,a105,load,a113,load,a121,check,both (fun _ => validChecked im w),
    both (fun _ => memberChecked im w),bind_ok_iff,OwnerContext.one]
  simp only [currentChecked im w clock room,and_assoc,exists_and_left,exists_eq_left,
    flat,low,high]

end Program.FlatDefaultOffer
