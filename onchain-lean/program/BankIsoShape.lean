import BankIsoStart

namespace Program.BankIsoShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankIsoStart BankSetupLedger

theorem header (room : 192 ≤ w.stackSp.toNat) (auth : parent p xs len w = .ok () t) :
    Checked w (marginPtr p xs) (OwnerPair.program p xs len) 1698 ∧ Frame w t 104 := by
  obtain ⟨⟨marker,_,own,size,_⟩,addr,_⟩ := (OwnerEntry.marginCheck ..).mp auth
  have f := OwnerScratch.marginFrame w t _ _ _ (by omega) addr
  refine ⟨⟨marker,own,size⟩,?_,f.keep,?_⟩
  · rw [f.sp,u64_sub_toNat_noWrap (by change 104 ≤ _;omega),show (104:Ptr).toNat = 104 by rfl]
    omega
  · have check : OwnerScratch.checkKey (w.stackSp-104) 4 (OwnerPair.program p xs len) 72
        (AccountView.keyPtr (marginPtr p xs))
        (OwnerScratch.marginArgs w (payer p xs) (marginPtr p xs)) = .ok () t := addr
    rw [checkedAddress check]
    simp only [OwnerScratch.marginArgs,pairTrace,wordTrace]
    rfl

variable (h : Context s p xs len e keys)
include h

theorem mapping (st : Start xs len) :
    CreateSingle.Mapping s (scratch s p xs) (payer p xs) (dst p xs) (system p xs)
      (OwnerPair.program p xs len) (CreateIso.buf s) 4 157 e (row s p xs 0)
      (row s p xs 3) (row s p xs 4)
      (CreateIso.seeds (row s p xs 1) (row s p xs 2) (sub s p xs len)) := by
  have cnt : xs.length = 5 := st.fits.1
  have pre := BankCreateFresh.fresh h.bank.wire (by omega) (by omega) st.fresh
  exact BankRegSearch.mapping h.bank.wire pre (h.service st) (initial s) rfl
    (area (Nat.le_trans (by decide) h.room) p xs) (by decide)

theorem parsed (st : Start xs len) (post : SvmState) :
    CreateWire.entry p s = .ok () post ↔ ∃ b w, opened s w p xs len b ∧
      CreateIso.complete (payer p xs) (marginPtr p xs) (marketPtr p xs) (dst p xs)
        (OwnerPair.program p xs len) (OwnerPair.message p xs) b w = .ok () post := by
  rw [route h.bank.wire h.bank.selector st.fits]
  exact CreateIso.run (mapping h st).input _ _ _ post

theorem window (st : Start xs len) (op : opened s w p xs len b) :
    BankRegWindow.Window s w p xs len 3 := by
  have cnt : xs.length = 5 := st.fits.1
  have call := (h.frame st b w op).1
  exact BankRegWindow.afterCall h.bank.wire (by omega) (by decide)
    st.fresh.1.payer st.fresh.1.dst (n := 157) (by decide) call.stack call.keep

theorem required (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 5 := fits.1
  have idx : 3 < xs.length := by omega
  have first := ok
  rw [route h.bank.wire h.bank.selector fits] at first
  simp only [body,CreateIso.parts,bind_ok_iff,OwnerContext.one] at first
  obtain ⟨v,fresh,_⟩ := first
  have st : Start xs len :=
    ⟨fits,(BankCreateFresh.required h.bank.wire idx (by omega : 4 < xs.length) fresh).1⟩
  obtain ⟨b,w,op,last⟩ := (parsed h st post).mp ok
  simp only [CreateIso.complete,CreateIsoGuard.authorize,bind_ok_iff,OwnerContext.one] at last
  obtain ⟨_,⟨t,auth,_,market,_⟩,_⟩ := last
  have win := window h st op
  have space := (h.frame st b w op).2
  obtain ⟨check,f⟩ := header space auth
  have mk := (BankFundReads.market (by have := f.level;omega) market).1
  have next := BankRegMiddle.next h.bank.wire idx win f
  exact ⟨st,BankRegMiddle.fieldAt h.bank.wire idx (by decide : 0 < 1) (by decide) win check,
    BankRegMiddle.fieldAt h.bank.wire idx (by decide : 0 < 2) (by decide) next mk⟩

end Program.BankIsoShape
