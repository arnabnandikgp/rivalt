import BankDomainSearch

namespace Program.BankDomainStage
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}

/-- A call can spend the payer word and initialize its own account.
The mint and all later slot intervals still belong to the input,
including short duplicate markers. -/
structure Stage (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (cut : Nat) : Prop where
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  payer : BankFundMeta.Fixed s t (accPtr p xs 0)
  keep : ∀ j, j < xs.length → (j = 2 ∨ cut ≤ j) → ∀ q : Ptr,
    (accPtr p xs j).toNat ≤ q.toNat → q.toNat < (accPtr p xs (j+1)).toNat → t.mem q = s.mem q

variable (wire : BankObserved.Input s p xs len)
include wire

theorem low (idx : j < xs.length) :
    s.stackSp.toNat ≤ (accPtr p xs j).toNat := by
  rw [wire.wire.accPtr_toNat (Nat.le_of_lt idx)]
  exact Nat.le_trans wire.low (Nat.le_trans wire.wire.aboveAccLo (by omega))

theorem base (cnt : xs.length = 9) (payer : (descriptor xs 0).isDup = false) :
    Stage s s p xs 3 := by
  have a := BankFundSpace.slot wire (by omega) payer
  have hi := (accPtr p xs (0+1)).toNat_lt
  have pad := a.pad
  exact ⟨Nat.le_refl _,⟨by omega,Nat.le_refl _,fun _ _ _ => rfl,fun _ _ _ => rfl⟩,
    fun _ _ _ _ _ _ => rfl⟩

variable (stage : Stage s t p xs k)
include stage

theorem step (cnt : 0 < xs.length) (f : Frame t u used) : Stage s u p xs k := by
  have level := f.level
  have sp := stage.level
  have first := low wire cnt
  have fit := stage.payer.fit
  have off : (accPtr p xs 0+ABI.accDataLenOffset).toNat = (accPtr p xs 0).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  exact ⟨by omega,⟨fit,by omega,
    fun q a b => (f.keep q (by omega)).trans (stage.payer.left q a b),
    fun q a b => (f.keep q (by omega)).trans (stage.payer.right q a b)⟩,
    fun j idx side q l r => (f.keep q (by have := low wire idx;omega)).trans
      (stage.keep j idx side q l r)⟩

theorem next (idx : i < xs.length) (prior : 3 ≤ i) (cut : k ≤ i)
    (payer : (descriptor xs 0).isDup = false) (dest : (descriptor xs i).isDup = false)
    (call : Call t u (accPtr p xs 0) (accPtr p xs i) n) (small : n.toNat ≤ 10240) :
    Stage s u p xs (i+1) := by
  have lo := stage.level
  have level := call.stack
  have a := BankFundSpace.slot wire (by omega) payer
  have first := low wire (by omega : 0 < xs.length)
  have pay := a.funds
  have gap := BankFundSpace.prior wire (by omega : 0 < i) (by omega) payer
  have d := BankFundSpace.slot wire idx dest
  have owner := d.owner
  have fit := stage.payer.fit
  have off : (accPtr p xs 0+ABI.accDataLenOffset).toNat = (accPtr p xs 0).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  refine ⟨by omega,⟨fit,by omega,?_,?_⟩,?_⟩
  · intro q l r
    exact (call.keep q (by omega) (by unfold Outside inSpanNat;constructor <;> omega)).trans
      (stage.payer.left q l r)
  · intro q l r
    exact (call.keep q (by omega) (by unfold Outside inSpanNat;constructor <;> omega)).trans
      (stage.payer.right q l r)
  · intro j jdx side q l r
    have start := BankFundSpace.prior wire (by omega : 0 < j) (by omega) payer
    refine (call.keep q (by omega) ?_).trans (stage.keep j jdx (by omega) q l r)
    unfold Outside inSpanNat
    refine ⟨by omega,?_⟩
    rcases side with left|right
    · have above := BankFundSpace.monotone wire (by omega : j+1 ≤ i) (by omega)
      omega
    · have below := BankFundSpace.prior wire (by omega : i < j) (by omega) dest
      omega

end Program.BankDomainStage
