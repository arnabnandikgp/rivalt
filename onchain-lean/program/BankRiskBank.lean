import BankSetupRegion
import BankRiskRefusal

namespace Program.BankRiskBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute BankSetupRisk
open BankSetupRegion BankSetupSpace
variable {keys : Nat → Key}

/- A conditional System contract supplies the rent/syscall result and
the locations it preserves. The market, governance, and signature tests
are properties of the caller and do not appear in this contract. -/
structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  lookups : Lookups s p xs len e
  create : ∀ t, auth (slots p xs len) s = .ok () t →
    BankSetupMap.Service t (args (slots p xs len) t)
      (accPtr p xs 0) (accPtr p xs 5) (accPtr p xs 6) (OwnerPair.program p xs len) 3 243 e
      (row s p xs 0) (row s p xs 5) (row s p xs 6)
      (ObserveRisk.seeds (row s p xs 2) (row s p xs 3))
  frame : ∀ t b w, auth (slots p xs len) s = .ok () t → opened t w (slots p xs len) b →
    BankSetupMap.Call t w (accPtr p xs 0) (accPtr p xs 5) 243 ∧
    w.stackSp.toNat+424 = t.stackSp.toNat ∧ w.unixTimestamp = t.unixTimestamp

structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  serialized : BankObserved.Input s p xs len
  canonical : BankAlias.Canonical xs keys
  id : BankWire.program s p xs len = e.runtime.clearing
  room : 800 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time
  passive : ∀ i, i < xs.length → (descriptor xs i).isDup = false →
    (descriptor xs i).owner = receiver s p xs len → (descriptor xs i).isExecutable = 0
  service : Layout xs (receiver s p xs len) len → Services s p xs len e

variable (runtime : Runtime s p xs len e keys) (shape : Layout xs (receiver s p xs len) len)
include runtime shape

theorem context : BankSetupTable.Context s p xs len e :=
  ⟨⟨runtime.serialized.wire,runtime.serialized.low,BankSetupRisk.unique shape⟩,runtime.id,
    by have := runtime.room;omega,fun i hi => runtime.passive i hi (BankSetupRisk.unique shape i hi),
    (runtime.service shape).lookups⟩

theorem reads {b : UInt8} (yes : auth (slots p xs len) s = .ok () t)
    (op : opened t u (slots p xs len) b) :
    ObserveRiskFinish.Readback u (slots p xs len) e (row s p xs 2) (row s p xs 3) (row s p xs 4) := by
  have tab := (context runtime shape).table
  have count := shape.count
  have room := runtime.room
  have f := (BankSetupTable.checked (code := 6004) runtime.serialized (by omega) (by omega) yes).2
  obtain ⟨call,sp,now⟩ := (runtime.service shape).frame t b u yes op
  have idx : 5 < xs.length := by omega
  have down := belowInput f call
  have clock : ObserveRisk.Clock u e := by
    have prior : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst f.trace
    have lev := f.level
    have low := runtime.serialized.low
    have aligned := runtime.aligned
    exact ⟨by omega,by omega,by omega,by rw [now,prior,runtime.now]⟩
  exact ⟨clock,accountKey tab f call idx (i := 2) (by decide) (by decide),
    accountKey tab f call idx (i := 3) (by decide) (by decide),
    accountData tab f call idx (i := 3) (by decide),accountData tab f call idx (i := 4) (by decide),
    Nat.le_trans down (Nat.le_trans tab.below (slot tab (i := 3) (by omega)).high),
    Nat.le_trans down (Nat.le_trans tab.below (slot tab (i := 4) (by omega)).high),
    Nat.le_trans down (pay tab (i := 0) (by omega)),Nat.le_trans down (pay tab idx),
    BankSetupSpace.before tab (Nat.zero_le _) idx,BankSetupSpace.before tab (Nat.le_refl _) idx,
    BankSetupSpace.key tab (i := 2) (by decide) idx,BankSetupSpace.key tab (i := 3) (by decide) idx,
    separate tab (i := 3) (by decide) idx (n := 83) (by decide),
    separate tab (i := 4) (by decide) idx (n := 51) (by decide)⟩

abbrev Linked (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  ObserveRiskEntry.Linked s p xs (slots p xs len) e (row s p xs 0) (row s p xs 1)
    (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5) (row s p xs 6) (cap s p xs len)

theorem link (tag : (BankWire.message s p xs len).take 8 = riskTag) :
    Linked s p xs len e := by
  have h := runtime.serialized
  have tab := (context runtime shape).table
  have cnt := shape.count
  have room := runtime.room
  have first : 0 < xs.length := by omega
  have idx : 5 < xs.length := by omega
  have sz : s.readU64 (afterAccsPtr p xs) = len := h.wire.ixLenEq
  refine ⟨by rw [sz];exact h.wire,by rw [sz];exact shape.wide,cnt,by rw [sz],
    (input h tag shape.wide).2,(BankLayout.instruction h.wire h.low).1,
    admin (context runtime shape) (by omega) shape.parents,pay tab first,
    BankSetupSpace.before tab (Nat.zero_le _) idx,
    fun _ => BankSetupRent.schedule,?_,fun _ _ _ yes op => reads runtime shape yes op⟩
  intro t yes
  have f := (BankSetupTable.checked (code := 6004) h (by omega) (by omega) yes).2
  have fresh := BankSetupFresh.linked h f first idx (j := 6) (by omega)
    shape.parents.1.first shape.dst shape.sys
  rw [shape.empty] at fresh
  exact BankSetupMap.mapping (BankSetupSearch.risk (by have := f.level;omega) (slots p xs len))
    (count := 3) (by decide) fresh ((runtime.service shape).create t yes)

end Program.BankRiskBank
