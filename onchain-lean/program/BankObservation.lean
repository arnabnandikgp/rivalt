import BankFeedFrame

namespace Program.BankObservation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}

/-! The last account is owned by the test oracle. Do not impose the
clearing ownership or non-executable premise on its header flags. -/
structure Common (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  table : Table s p xs len
  receiver : BankWire.program s p xs len = e.runtime.clearing
  domain : Data xs 0 82
  market : Data xs 1 83
  state : Data xs 2 51
  risk : Data xs 3 243
  room : 784 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = e.clock.time

variable (h : Common s p xs len e)
include h

theorem beginFrame : Frame s (start s) 40 :=
  ⟨BankRefreshPost.clock (by have := h.room;omega),fun _ _ => rfl,rfl⟩

theorem valid : ValidSerializedInput (start s) p xs len := by
  have w := h.table.wire
  exact ⟨w.aboveAccLo,w.noWrap,w.lenLt64,w.numAccsEq,w.slotsValid,w.ixLenEq⟩

theorem pid (frame : Frame s t used) :
    Address.Stored t (OwnerPair.program p xs len) e.runtime.clearing := by
  rw [← h.receiver]
  exact keyAfter (BankLayout.instruction h.table.wire h.table.below).2.2 frame

theorem address (frame : Frame s t used) (idx : i < xs.length) :
    Address.Stored t (AccountView.keyPtr (accPtr p xs i)) (row s p xs i).account.key :=
  keyAfter (slot h.table idx).info.address frame

theorem account (frame : Frame s t used) (data : Data xs i n) :
    Image t (accPtr p xs i) (row s p xs i) :=
  after (BankTable.image h.table data) frame

theorem layout (afterRisk : 3 < i) (idx : i < xs.length) :
    ObserveWrite.Layout (GovernRoute.data p xs 1) (GovernRoute.data p xs 2)
      (GovernRoute.data p xs 3) (accPtr p xs i) := by
  have m := BankRegion.ends h.table h.market.index (by decide : 1 < 3) (Nat.le_of_lt h.risk.index)
  have a := BankRegion.ends h.table h.risk.index afterRisk (Nat.le_of_lt idx)
  rw [h.market.width] at m
  rw [h.risk.width] at a
  have pos := BankRegion.offset h.table h.risk.index
  have lo := (bound h.table idx).key
  have hi := (bound h.table idx).data
  exact ⟨by omega,BankTable.next h.table h.state h.risk.index,by omega,by omega⟩

theorem feed (frame : Frame s t used) (idx : i < xs.length)
    (width : (descriptor xs i).dataLen.toNat = 102) :
    ObserveFeed.Image t (GovernRoute.data p xs 1) (accPtr p xs i) (row s p xs 1) (row s p xs i) := by
  have f := slot h.table idx
  have b := bound h.table idx
  have lo := h.table.below
  have pos := b.base
  have lim := b.limit
  rw [b.data] at lim
  have hi := (accPtr p xs (i+1)).toNat_lt
  have ex : (accPtr p xs i+ABI.accIsExecutableOffset).toNat = (accPtr p xs i).toNat+3 :=
    u64_add_ofNat_toNat_noWrap (k := 3) (by omega)
  have level := frame.level
  have high := Nat.le_trans lo f.high
  have preserved := GovernInput.below frame
  exact ⟨(account h frame h.market).bytes,BankTable.size.trans h.market.width,
    OwnerAdmission.metaAfter f.info preserved (by omega),BankTable.size.trans width,
    OwnerScratch.keepInput f.data high preserved,by omega,
    by rw [SvmState.readU8,frame.keep _ f.flag];exact f.writable,
    by rw [SvmState.readU8,frame.keep _ (by omega)];exact f.executable⟩

end Program.BankObservation
