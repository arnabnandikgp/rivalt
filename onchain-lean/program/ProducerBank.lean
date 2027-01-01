import ProducerVerified
import BankTable
import FundReportInput

namespace Program.ProducerBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRule BankTable GovernInput
variable {s t : SvmState} {p len q : Ptr} {xs : List SerializedAccSpec} {i j used : Nat}
    {msg : Bytes}

/-- Only the two slots passed to the check need original headers. Other
accounts, including duplicate markers, are the enclosing parser's responsibility. -/
structure Original (xs : List SerializedAccSpec) (i : Nat) : Prop where
  inside : i < xs.length
  original : (descriptor xs i).isDup = false

theorem field (im : BytesAt s q msg) (high : s.stackSp.toNat ≤ q.toNat)
    (i : Nat) (fit : i+32 ≤ msg.length) :
    Address.Stored s (q+UInt64.ofNat i) (FundReportInput.key32 msg i) := by
  have bound := im.fits
  have off : (q+UInt64.ofNat i).toNat = q.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  exact ⟨by omega,by rw [width];omega,FundReportInput.source im i fit⟩

variable (wire : ValidSerializedInput s p xs len) (lo : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
include wire lo

theorem view (orig : Original xs i) (frame : Frame s t used) :
    View t (accPtr p xs i) (record s p xs i) := by
  have idx := member orig.inside
  have im := (BankSlot.setup wire lo idx orig.original).1
  have src : MakerHeader.Image s (accPtr p xs i) (record s p xs i) :=
    ⟨im.info,Nat.le_trans lo im.high,im.data,by rw [BankTable.size];exact UInt64.toNat_lt _⟩
  obtain ⟨_,start,_,_,limit⟩ := BankLayout.slot wire idx orig.original
  have high : s.stackSp.toNat ≤ (accPtr p xs i + ABI.accIsExecutableOffset).toNat := by
    have off : (accPtr p xs i + ABI.accIsExecutableOffset).toNat = (accPtr p xs i).toNat+3 :=
      u64_add_ofNat_toNat_noWrap (k := 3) (by omega)
    rw [off]
    exact Nat.le_trans (Nat.le_trans lo start) (Nat.le_add_right _ _)
  refine ⟨MakerHeader.later src frame,?_⟩
  rw [SvmState.readU8,frame.keep _ high]
  exact im.executable

theorem signed (fit : 44 ≤ len.toNat) :
    Address.Stored s (OwnerPair.message p xs+12)
      (FundReportInput.key32 (BankWire.message s p xs len) 12) := by
  have layout := BankLayout.instruction wire lo
  exact field layout.2.1 layout.1 12 (by rw [BankWire.message,BankWire.length];exact fit)

theorem stored (orig : Original xs i) (fit : 206 ≤ (descriptor xs i).dataLen.toNat) :
    Address.Stored s (AccountView.dataPtr (accPtr p xs i)+174) (key (record s p xs i) 174) := by
  have im := (BankSlot.setup wire lo (member orig.inside) orig.original).1
  exact field im.data (Nat.le_trans lo im.high) 174 (by rw [BankWire.raw,BankWire.length];exact fit)

theorem input (a : Original xs i) (b : Original xs j)
    {expected : Ptr} {k : Key} (id : Address.Stored s expected k)
    (frame : Frame s t used) (space : ProducerSlice.Space t) :
    ProducerVerified.Input t (accPtr p xs i) (accPtr p xs j) expected
      (record s p xs i) (record s p xs j) k :=
  ⟨view wire lo a frame,view wire lo b frame,keyAfter id frame,space⟩

end Program.ProducerBank
