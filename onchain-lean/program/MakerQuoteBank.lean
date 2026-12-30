import MakerQuoteCaller

namespace Program.MakerQuoteBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRoute (gate prepare)
open BankTable (descriptor)
open MakerWire (row)
open GovernInput GovernCheck
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
  {e : MakerRule.Env} {keys : Nat → Key}

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 400 < s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  program : BankWire.program s p xs len = e.program
  caller : s.callerProgramId = Governance.asBytes e.program
  slot : s.slot = e.slot
  time : s.unixTimestamp.toBitVec.toInt = e.unix
  lookup : xs.length = 2 → 619 ≤ (row s p xs 0).data.length →
    MakerLookup.bookResult s (accPtr p xs 0) (OwnerPair.program p xs len) =
      e.address (bookSeeds (row s p xs 0))
  price : xs.length = 2 → BankOriginal.Unique xs →
    ∀ t, MakerPublish.book (accPtr p xs 0) (OwnerPair.program p xs len) s = .ok () t →
    82 ≤ (row s p xs 1).data.length →
      MakerLookup.priceResult t (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len) =
        e.address (priceSeeds (row s p xs 0) (row s p xs 1))

variable (h : Context s p xs len e keys)

theorem last (len count : Ptr) (s t : SvmState) :
    (SolanaM.require (len >= 142) Err.invalidInstructionData >>= fun _ =>
      SolanaM.require (count == 2) 6000) s = .ok () t ↔
      (142 ≤ len.toNat ∧ count.toNat = 2) ∧ t = s := by
  simp [bind_ok_iff,require_ok_iff,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,and_assoc]

theorem quiet (p len : Ptr) (xs : List SerializedAccSpec) :
    BankTrace.Silent (gate p len xs) := by
  have checks := MakerIdentity.silent (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)
  unfold gate prepare
  apply BankTrace.bind checks.1
  intro
  apply BankTrace.bind checks.2
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.require _ _

include h

theorem id : Address.Stored s (OwnerPair.program p xs len) e.program := by
  rw [← h.program]
  exact (BankLayout.instruction h.input.wire h.input.low).2.2

theorem image {i : Nat} (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := (BankSlot.setup h.input.wire h.input.low (BankTable.member hi) orig).1
  exact ⟨im.info,Nat.le_trans h.input.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem original (ok : gate p len xs s = .ok () t) :
    xs.length = 2 ∧ BankOriginal.Unique xs ∧ t.callerProgramId = s.callerProgramId := by
  simp only [gate,prepare,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,one,w,two,x,pass,done⟩ := ok
  obtain ⟨⟨_,num⟩,eq⟩ := (last len _ w t).mp ((bind_ok_iff ..).mpr ⟨(),x,pass,done⟩)
  rw [MakerRoute.countEq h.input.wire] at num
  have first := BankDescriptor.original h.input (i := 0) (by omega)
    (BankObserved.initial _) (MakerOriginal.bookMarker one)
  have room := h.room
  have lookup := MakerBound.bookBound (image h (by omega) first) (id h)
    (by omega) (h.lookup num)
  have second := BankDescriptor.original h.input (i := 1) (by omega) (lookup.frame _ one)
    (MakerOriginal.priceMarker two)
  refine ⟨num,?_,by rw [eq,MakerQuoteCaller.priceId two,MakerQuoteCaller.bookId one]⟩
  intro i hi
  match i with
  | 0 => exact first
  | 1 => exact second
  | i+2 => omega

end Program.MakerQuoteBank
