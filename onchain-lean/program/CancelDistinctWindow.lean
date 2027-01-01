import CancelDistinctKeeper
import PlacementAliasVisit

namespace Program.CancelDistinctWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open CancelAliasWindow (Window)
open CollectView (Effect)
open GovernInput (Frame compose)
open CancelAliasMask (Original)
variable {s t u v w z bank : SvmState} {ctx p len q amount a acc : Ptr}
    {xs : List SerializedAccSpec} {m n : Nat} {ip : Raw}
open BankTable (descriptor)
open PlacementMemberKeep (Local)
open CollectTable (input)
open AccountImage (KeyAt)
variable {r dst pagePtr cell i : Ptr} {raw : Raw} {k : Key}

def Passive (xs : List SerializedAccSpec) :=
  ∀ j, 7 ≤ j → j < xs.length → (descriptor xs j).isDup = false → (descriptor xs j).isExecutable = 0

theorem localStep (win : Window s t p xs len ctx m) (hi : ctx.toNat+424 ≤ s.stackSp.toNat)
    (f : Local t u ctx n) : Window s u p xs len ctx (m+n) := by
  have lo := win.lo
  have limit := s.stackSp.toNat_lt
  have outer := win.view.frame.level
  have inner := f.level
  have same (offset : Nat) (bound : offset ≤ 152) :
      u.readU64 (ctx+UInt64.ofNat offset) = t.readU64 (ctx+UInt64.ofNat offset) := by
    have eq : (ctx+UInt64.ofNat offset).toNat = ctx.toNat+offset :=
      u64_add_ofNat_toNat_noWrap (by omega)
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact f.keep j (by omega) (.inl (by omega))
  have mask : u.readU64 (ctx+32) = t.readU64 (ctx+32) := same 32 (by decide)
  refine ⟨⟨win.view.bank,⟨by omega,?_,f.trace.trans win.view.frame.trace⟩,
    win.view.many,win.view.cap,(same 24 (by decide)).trans win.view.size,
    (same 152 (by decide)).trans win.view.start,win.view.below,
    by rw [mask];exact win.view.prior⟩,by omega,win.hi⟩
  intro j ge
  exact (f.keep j (by omega) (.inr (by omega))).trans (win.view.frame.keep j ge)

theorem pick (pass : Passive xs) (win : Window s t p xs len ctx m)
    (key : KeyAt t q k) (ok : TickSelect.findPage ctx q t = .ok acc u) :
    Window s u p xs len ctx m ∧ Effect t u ctx 0 ∧ ∃ j, 7 ≤ j ∧ j < xs.length ∧
      acc = accPtr p xs j ∧ (descriptor xs j).isDup = false ∧
      GovernInput.Image (input u) acc (BankTable.record s p xs j) := by
  obtain ⟨⟨i,hit,rfl,rfl⟩,bits⟩ := CancelAliasSelect.tick win.view key ok
  have hi := win.hi
  have top := s.stackSp.toNat_lt
  have off : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have mark : Effect t (CollectLookup.mark t ctx i) ctx 0 := by
    refine ⟨rfl,?_,rfl⟩
    intro j _ skip
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  have later := CancelAliasWindow.effect win mark bits
  have im := BankWithdrawalSlot.image win.view.bank hit.1 hit.2.1 (pass _ (by omega) hit.1 hit.2.1)
  exact ⟨later,mark,_,by omega,hit.1,rfl,hit.2.1,
    CollectTable.moved (BankWithdrawalSlot.stable win.view.bank later.view.frame) im⟩

end Program.CancelDistinctWindow
