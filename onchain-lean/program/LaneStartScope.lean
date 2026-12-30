import LaneStartServices

namespace Program.LaneStartScope
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open MakerDynamic (data name)
def Away (p : Ptr) (xs : List SerializedAccSpec) (j : Ptr) :=
  Outside (payer p xs) (position p xs) 157 j ∧ Outside (payer p xs) (lane p xs) 191 j

structure Scope (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ j, s.stackSp.toNat ≤ j.toNat → Away p xs j → t.mem j = s.mem j

theorem together (a : Call s t (payer p xs) (position p xs) 157)
    (b : Call t u (payer p xs) (lane p xs) 191) : Scope s u p xs :=
  ⟨Nat.le_trans b.stack a.stack,fun j hi sep =>
    (b.keep j (Nat.le_trans a.stack hi) sep.2).trans (a.keep j hi sep.1)⟩

theorem later (a : Scope s t p xs) (fr : Frame t u used) : Scope s u p xs :=
  ⟨Nat.le_trans (by have := fr.level;omega) a.stack,fun j hi sep =>
    (fr.keep j (Nat.le_trans a.stack hi)).trans (a.keep j hi sep)⟩

variable (tab : Table s p xs len) (many : 14 ≤ xs.length)
include tab

open ProducerScope (region outside)
include many
theorem instruction (fr : Scope s t p xs) : BytesAt t (ix p xs) (message s p xs len) := by
  obtain ⟨above,im,_⟩ := BankLayout.instruction tab.wire tab.below
  apply BankFundMeta.keep im
  intro j lo _
  apply fr.keep j (Nat.le_trans above lo)
  exact ⟨region tab (i := 7) (by omega) (by decide) (by decide) j lo,
    region tab (i := 8) (by omega) (by decide) (by decide) j lo⟩

theorem outsideSlot (hi : i < xs.length) (notPayer : i ≠ 1) (notPos : i ≠ 7) (notLane : i ≠ 8)
    (fr : Scope s t p xs) (j : Ptr) (low : (accPtr p xs i).toNat ≤ j.toNat)
    (high : j.toNat < (accPtr p xs (i+1)).toNat) : t.mem j = s.mem j :=
  fr.keep j (Nat.le_trans tab.below (Nat.le_trans (BankTable.bound tab hi).base low))
    ⟨outside tab (by omega) hi notPayer (by omega) notPos (by decide) j low high,
     outside tab (by omega) hi notPayer (by omega) notLane (by decide) j low high⟩

theorem retained (hi : i < xs.length) (notPayer : i ≠ 1) (notPos : i ≠ 7) (notLane : i ≠ 8)
    (fr : Scope s t p xs) :
    ProducerRule.View t (accPtr p xs i) (row s p xs i) ∧
    funds t (accPtr p xs i) = funds s (accPtr p xs i) := by
  have a := BankTable.slot tab hi
  have b := BankTable.bound tab hi
  have d := b.data
  have limit := b.limit
  have fit := MakerInitRead.fit tab hi
  have same := outsideSlot tab many hi notPayer notPos notLane fr
  have header : BankFrame.same s t (accPtr p xs i) 88 := fun j lo _ => same j lo (by omega)
  have off : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have fixed : BankFundMeta.Fixed s t (accPtr p xs i) :=
    ⟨fit,fr.stack,fun j lo _ => header j lo (by omega),fun j _ _ => header j (by omega) (by omega)⟩
  refine ⟨⟨⟨BankFundMeta.info fixed a.info,Nat.le_trans fr.stack (Nat.le_trans tab.below a.high),
    BankFundMeta.keep a.data ?_,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩,(BankFundMeta.bit fixed 3 (by decide)) ▸ a.executable⟩,
    congrArg UInt64.toNat (BankFrame.word header fit 72 (by decide))⟩
  rw [BankTable.size]
  intro j lo high
  unfold data at lo high
  exact same j (by omega) (by omega)

end Program.LaneStartScope
