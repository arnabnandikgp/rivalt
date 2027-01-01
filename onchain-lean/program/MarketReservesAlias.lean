import MarketReservesInput

namespace Program.MarketReservesAlias
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle rows distinct)
open MarketReservesWire (slots resolve)
open MarketReservesHeader (Images Original)
open MarketReservesInput
open BankTable (descriptor)
open StartInput (Input)
open OrderRule (Row)
open OrderInput (name)
variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row}

variable (h : Input s p len xs rt (bundleRows b rest))
    (ref : Reference xs (bundleRows b rest))
include h

theorem splitSlots :
    Original s (slots p xs len) ↔ Originals xs ∧ s.mem (accPtr p xs 5) ≠ 0 := by
  have m := many h
  constructor
  · rintro ⟨c,d,a,y,auth,v,i,f,l,t,z⟩
    refine ⟨?_,auth⟩
    intro j hj ne
    rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 6 ∨ j = 7 ∨ j = 8 ∨
        j = 9 ∨ j = 10 ∨ j = 11 by omega with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
    · rw [Bool.eq_false_iff,ne_eq,h.canonical.repeated 0 (by omega)]
      rintro ⟨_,lt,_⟩
      omega
    · exact (marked h (i:=1) (by decide)).mp c
    · exact (marked h (i:=2) (by decide)).mp d
    · exact (marked h (i:=3) (by decide)).mp a
    · exact (marked h (i:=4) (by decide)).mp y
    · exact (marked h (i:=6) (by decide)).mp v
    · exact (marked h (i:=7) (by decide)).mp i
    · exact (marked h (i:=8) (by decide)).mp f
    · exact (marked h (i:=9) (by decide)).mp l
    · exact (marked h (i:=10) (by decide)).mp t
    · exact (marked h (i:=11) (by decide)).mp z
  · rintro ⟨orig,auth⟩
    have slot (i : Nat) (lt : i < 12) (ne : i ≠ 5) := (marked h lt).mpr (orig i lt ne)
    exact ⟨slot 1 (by decide) (by decide),
      slot 2 (by decide) (by decide),
      slot 3 (by decide) (by decide),
      slot 4 (by decide) (by decide),
      auth,
      slot 6 (by decide) (by decide),
      slot 7 (by decide) (by decide),
      slot 8 (by decide) (by decide),
      slot 9 (by decide) (by decide),
      slot 10 (by decide) (by decide),
      slot 11 (by decide) (by decide)⟩

include ref

theorem authority (o : Originals xs) :
    s.mem (accPtr p xs 5) ≠ 0 ↔ name (bundleRows b rest) 5 ≠ name (bundleRows b rest) 0 := by
  have m := many h
  have idx : 5 < xs.length := by omega
  have mark : s.mem (accPtr p xs 5) = BankWithdrawalCursor.marker xs 5 :=
    BankWithdrawalCursor.read h.bank (BankObserved.initial s) idx
  rw [mark,BankWithdrawalCursor.marker]
  split
  · next dup =>
    obtain ⟨lt,eq⟩ := ref dup
    constructor
    · intro ne same
      have pos : 0 < (descriptor xs 5).dupIdx.toNat := Nat.pos_of_ne_zero (fun e => ne (UInt8.toNat_inj.mp e))
      have d := (h.canonical.repeated _ (by omega : (descriptor xs 5).dupIdx.toNat < xs.length)).mpr
        ⟨0,pos,same.symm.trans eq.symm⟩
      rw [o (descriptor xs 5).dupIdx.toNat (by omega) (by omega)] at d
      contradiction
    · intro ne zero
      rw [zero,UInt8.toNat_zero] at eq
      exact ne eq.symm
  · next no =>
    refine iff_of_true (by decide) ?_
    exact fun same => no ((h.canonical.repeated 5 idx).mpr ⟨0,by decide,same.symm⟩)

theorem original : Original s (slots p xs len) ↔ distinct b := by
  have m := many h
  rw [splitSlots h,←separation b rest]
  constructor
  · rintro ⟨o,a⟩
    have ok (i : Nat) (lt : i < 12) (ne : i ≠ 5) :=
      (fresh h (i:=i) (by omega)).mp (o i lt ne)
    exact ⟨ok 1 (by decide) (by decide),
      ok 2 (by decide) (by decide),
      ok 3 (by decide) (by decide),
      ok 4 (by decide) (by decide),
      (authority h ref o).mp a,
      ok 6 (by decide) (by decide),
      ok 7 (by decide) (by decide),
      ok 8 (by decide) (by decide),
      ok 9 (by decide) (by decide),
      ok 10 (by decide) (by decide),
      ok 11 (by decide) (by decide)⟩
  · rintro ⟨c,d,mk,y,a,v,i,f,l,t,z⟩
    have o : Originals xs := by
      intro j hj ne
      apply (fresh h (i:=j) (by omega)).mpr
      rcases show j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 ∨ j = 6 ∨ j = 7 ∨ j = 8 ∨
          j = 9 ∨ j = 10 ∨ j = 11 by omega with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
      · simp [Fresh]
      · exact c
      · exact d
      · exact mk
      · exact y
      · exact v
      · exact i
      · exact f
      · exact l
      · exact t
      · exact z
    exact ⟨o,(authority h ref o).mpr a⟩

end Program.MarketReservesAlias
