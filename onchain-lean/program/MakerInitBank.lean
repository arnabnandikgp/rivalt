import MakerInitRoute

namespace Program.MakerInitBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitSeeds (bookArgs priceArgs)

abbrev ixPtr := OwnerPair.message
abbrev pidPtr := OwnerPair.program
abbrev one (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (bb : UInt8) :=
  MakerInitOpen.First s t (actor p xs) (dstB p xs) (program p xs) (pidPtr p xs len) (ixPtr p xs) bb
abbrev two (t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (pb : UInt8) :=
  MakerInitOpen.Second t u (actor p xs) (dstB p xs) (dstP p xs) (program p xs) (pidPtr p xs len) pb
abbrev cash (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  funds s (actor p xs)
abbrev bill (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [cash s p xs,0,0,funds s (program p xs)]
abbrev accounts (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3]

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  distinct : BankAlias.Distinct keys xs.length
  pid : BankWire.program s p xs len = e.runtime.clearing
  unpaid : xs.length = 4 → (descriptor xs 1).lamports = 0 ∧ (descriptor xs 2).lamports = 0
  lookup : xs.length = 4 → Selected s p xs len →
    Service s (bookArgs s (actor p xs) (ixPtr p xs)) (actor p xs) (dstB p xs) (program p xs)
      (pidPtr p xs len) 3 619 e (row s p xs 0) (row s p xs 1) (row s p xs 3)
      (MakerInitRule.bookSeeds (row s p xs 0) (message s p xs len))
  bookCall : xs.length = 4 → Selected s p xs len → ∀ t bb, one s t p xs len bb →
    Call s t (actor p xs) (dstB p xs) 619 ∧ 160 ≤ t.stackSp.toNat
  nextLookup : xs.length = 4 → Selected s p xs len → ∀ t bb, one s t p xs len bb →
    Service t (priceArgs t (dstB p xs)) (actor p xs) (dstP p xs) (program p xs)
      (pidPtr p xs len) 2 82 e (row s p xs 0) (row s p xs 2) (row s p xs 3)
      (MakerInitRule.priceSeeds (row s p xs 1))
  priceCall : xs.length = 4 → Selected s p xs len → ∀ t u bb pb, one s t p xs len bb →
    two t u p xs len pb → Call t u (actor p xs) (dstP p xs) 82 ∧
      704 ≤ u.stackSp.toNat ∧ u.stackSp.toNat % 8 = 0 ∧ u.slot = s.slot

variable (h : Context s p xs len e keys) (four : xs.length = 4) (selected : Selected s p xs len)
include h

theorem table : Table s p xs len :=
  ⟨h.input.wire,h.input.low,(BankAlias.distinct h.serial).mpr h.distinct⟩

include four

theorem distinct :
    MakerInitTerms.Distinct (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
  have named (i : Nat) (lt : i < xs.length) : (row s p xs i).account.key = keys i :=
    BankAlias.named h.serial (table h).original lt
  have o := named (i := 0) (by omega)
  have b := named (i := 1) (by omega)
  have a := named (i := 2) (by omega)
  exact ⟨by rw [b,a];exact h.distinct 2 (by omega) 1 (by decide),
    by rw [o,b];exact h.distinct 1 (by omega) 0 (by decide),
    by rw [o,a];exact h.distinct 2 (by omega) 0 (by decide)⟩

theorem links (j : Nat) (which : j = 1 ∨ j = 2) :
    BankCreateFresh.Linked s p xs j 3 0 := by
  have orig := (table h).original
  have zero := h.unpaid four
  refine BankCreateFresh.fresh h.input (by omega) (by omega)
    ⟨⟨orig 0 (by omega),orig j (by omega),orig 3 (by omega)⟩,?_⟩
  rcases which with rfl|rfl
  · exact zero.1
  · exact zero.2

include selected

theorem mapping :
    MakerInitFunds.Context s (actor p xs) (dstB p xs) (dstP p xs) (program p xs) (pidPtr p xs len)
      (ixPtr p xs) e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
      (message s p xs len) := by
  have call := h.bookCall four selected
  refine ⟨links h four 1 (.inl rfl),Nat.le_trans (by decide) h.input.room,h.lookup four selected,?_,
    fun t bb ok => (call t bb ok).2,h.nextLookup four selected,
    fun t bb ok => (call t bb ok).1.schedule⟩
  intro t bb ok
  exact BankCreationCarry.linked (table h) (by omega : 1 < xs.length) (by decide) (by decide)
    h.input.low (call t bb ok).1 (by decide) (by omega) (by decide) (by omega)
    (links h four 2 (.inr rfl))

end Program.MakerInitBank
