import FirmEnrollBlank

namespace Program.FirmEnrollScope
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}

structure Scope (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ j, s.stackSp.toNat ≤ j.toNat → Outside (payer p xs) (dest p xs) 1750 j → t.mem j = s.mem j

variable (tab : BankTable.Table s p xs len) (n : 7 ≤ xs.length)
include tab n

theorem apart (j : Ptr) (away : Outside (payer p xs) (dest p xs) 1750 j) :
    ¬inSpanNat (data (dest p xs)) 1750 j := by
  have b := BankCreationCarry.slot tab (i := 5) (by omega)
  have high := b.data
  have low := b.owner
  have no : ¬inSpanNat (AccountView.ownerPtr (accPtr p xs 5)) (48+1750) j := away.2
  unfold inSpanNat data dest at *
  omega

theorem instruction (fr : Scope s t p xs) :
    BytesAt t (OwnerPair.message p xs) (message s p xs len) := by
  obtain ⟨above,im,_⟩ := BankLayout.instruction tab.wire tab.below
  apply BankFundMeta.keep im
  intro j lo _
  have limit := BankSetupSpace.message tab (i := 5) (n := 1750) (by omega) (by decide)
  have paid := BankSetupSpace.before tab (by decide : 1 ≤ 5) (by omega)
  have b := BankCreationCarry.slot tab (i := 5) (by omega)
  have high := b.data
  have low := b.owner
  unfold GovernRoute.data at limit paid
  apply fr.keep j (by omega)
  change ¬inSpanNat (accPtr p xs 1+ABI.accLamportsOffset) 8 j ∧
    ¬inSpanNat (AccountView.ownerPtr (accPtr p xs 5)) (48+1750) j
  unfold inSpanNat
  constructor <;> omega

theorem outsideSlot (hi : i < xs.length) (notPayer : i ≠ 1) (notBook : i ≠ 5)
    (fr : Scope s t p xs) (j : Ptr) (low : (accPtr p xs i).toNat ≤ j.toNat)
    (high : j.toNat < (accPtr p xs (i+1)).toNat) : t.mem j = s.mem j := by
  have above := (BankTable.bound tab hi).base
  apply fr.keep j (Nat.le_trans tab.below (by omega))
  have a := BankCreationCarry.slot tab (i := 1) (by omega)
  have b := BankCreationCarry.slot tab (i := 5) (by omega)
  have coin := a.funds
  have who := b.owner
  have first := a.data
  have last := b.data
  change ¬inSpanNat (accPtr p xs 1+ABI.accLamportsOffset) 8 j ∧
    ¬inSpanNat (AccountView.ownerPtr (accPtr p xs 5)) (48+1750) j
  unfold inSpanNat
  constructor
  · by_cases early : i < 1
    · have := BankRegion.order tab (i := i+1) early (by omega);omega
    · have sep := BankSetupSpace.boundary tab (i := 1) (j := i) (n := 0) (by omega) hi (by decide)
      unfold GovernRoute.data at sep
      omega
  · by_cases early : i < 5
    · have := BankRegion.order tab (i := i+1) early (by omega);omega
    · have sep := BankSetupSpace.boundary tab (i := 5) (j := i) (n := 1750) (by omega) hi (by decide)
      unfold GovernRoute.data at sep
      omega

theorem retained (hi : i < xs.length) (notPayer : i ≠ 1) (notBook : i ≠ 5)
    (fr : Scope s t p xs) :
    MakerHeader.Image t (accPtr p xs i) (row s p xs i) ∧
    funds t (accPtr p xs i) = funds s (accPtr p xs i) := by
  have a := BankTable.slot tab hi
  have b := BankTable.bound tab hi
  have d := b.data
  have limit := b.limit
  have fit := MakerInitRead.fit tab hi
  have same := outsideSlot tab n hi notPayer notBook fr
  have header : BankFrame.same s t (accPtr p xs i) 88 := fun j lo _ => same j lo (by omega)
  have off : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have fixed : BankFundMeta.Fixed s t (accPtr p xs i) :=
    ⟨fit,fr.stack,fun j lo _ => header j lo (by omega),fun j _ _ => header j (by omega) (by omega)⟩
  refine ⟨⟨BankFundMeta.info fixed a.info,Nat.le_trans fr.stack (Nat.le_trans tab.below a.high),
    BankFundMeta.keep a.data ?_,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩,
    congrArg UInt64.toNat (BankFrame.word header fit 72 (by decide))⟩
  rw [BankTable.size]
  intro j lo high
  unfold data at lo high
  exact same j (by omega) (by omega)

end Program.FirmEnrollScope
