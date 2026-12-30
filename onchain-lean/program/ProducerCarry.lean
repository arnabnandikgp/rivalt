import ProducerFront
import BankCreationCarry

namespace Program.ProducerCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTable (Table)
open BankSetupSpace BankSetupMap BankFundMeta
open BankCreationCarry (slot)
open MakerWire (row)
variable {s t u : SvmState} {p len n : Ptr} {xs : List SerializedAccSpec} {i j k : Nat}
variable (tab : Table s p xs len)
include tab

/- The rent payer for both creations is the owner in slot 1. Preserve
the later destination's original balance, including nonzero balances. -/
variable (idx : i < xs.length) (nz : 1 < i) (small : n.toNat ≤ 10240)
    (low : t.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (call : Call t u (accPtr p xs 1) (accPtr p xs i) n)
include idx nz low call

theorem payerFixed : Fixed t u (accPtr p xs 1) := by
  have place := slot tab (Nat.lt_trans nz idx)
  have sep := boundary tab nz idx (n := 0) (by decide)
  unfold GovernRoute.data at sep
  have limit := (accPtr p xs i).toNat_lt
  have bottom := place.low
  have coin := place.funds
  have data := place.data
  have endAt := (slot tab idx).owner
  have lenOff : (accPtr p xs 1+ABI.accDataLenOffset).toNat = (accPtr p xs 1).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have unchanged (k : Ptr) (above : (accPtr p xs 1).toNat ≤ k.toNat)
      (hi : k.toNat < (accPtr p xs 1).toNat+72 ∨
        (accPtr p xs 1).toNat+80 ≤ k.toNat ∧ k.toNat < (accPtr p xs 1).toNat+88) :
      u.mem k = t.mem k := by
    apply call.keep k (by omega)
    unfold Outside inSpanNat
    constructor <;> omega
  exact ⟨by omega,call.stack,fun k l r => unchanged k l (.inl r),
    fun k l r => unchanged k (by omega) (by omega)⟩

include small

theorem tail (later : i < j) (hi : j < xs.length) :
    Fixed t u (accPtr p xs j) ∧
    u.readU64 (accPtr p xs j+ABI.accLamportsOffset) =
      t.readU64 (accPtr p xs j+ABI.accLamportsOffset) := by
  have bottom := (slot tab hi).low
  have endAt := (slot tab idx).owner
  have atData := (slot tab idx).data
  have full := (AccountView.dataPtr (accPtr p xs j)).toNat_lt
  have data := (slot tab hi).data
  have sep := boundary tab later hi small
  unfold GovernRoute.data at sep
  have first := before tab (Nat.le_of_lt nz) idx
  unfold GovernRoute.data at first
  have same : BankFrame.same t u (accPtr p xs j) 88 := by
    intro x l _
    exact call.keep x (by omega) (by unfold Outside inSpanNat;constructor <;> omega)
  have pos : (accPtr p xs j+ABI.accDataLenOffset).toNat = (accPtr p xs j).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  exact ⟨⟨by omega,call.stack,fun _ l r => same _ l (by omega),
    fun _ l r => same _ (by omega) (by omega)⟩,BankFrame.word same (by omega) 72 (by decide)⟩

theorem linked {amount : UInt64} (later : i < j) (hi : j < xs.length) (sys : i < k) (bound : k < xs.length)
    (view : CreateFresh.Linked t (accPtr p xs 1) (accPtr p xs j) (accPtr p xs k)
      (row s p xs 1) (row s p xs j) (row s p xs k) amount) :
    CreateFresh.Linked u (accPtr p xs 1) (accPtr p xs j) (accPtr p xs k)
      (row s p xs 1) (row s p xs j) (row s p xs k) amount := by
  have g := payerFixed tab idx nz low call
  obtain ⟨dst,coin⟩ := tail tab idx nz small low call later hi
  have y := (tail tab idx nz small low call sys bound).1
  refine ⟨info g view.payer,info dst view.dest,info y view.program,?_,?_,?_,?_,?_,
    coin.trans view.funds,view.size⟩
  · exact (bit g 1 (by decide)) ▸ view.signed
  · exact (bit g 2 (by decide)) ▸ view.debit
  · exact (bit dst 2 (by decide)) ▸ view.credit
  · exact (bit y 3 (by decide)) ▸ view.executable
  · exact (bit dst 3 (by decide)) ▸ view.target

end Program.ProducerCarry
