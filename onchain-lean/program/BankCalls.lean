import BankSelector

namespace Program.BankCalls
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! Runtime assumptions only. Account flags, size, data and tag
are inputs rather than premises of the two-account decision. -/
structure Context (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  wire : ValidSerializedInput s p [a,d] len
  program : BankWire.program s p [a,d] len = r.clearing
  aligned : OwnerClock.Aligned s
  service : a.isDup = false → d.isDup = false → d.dataLen.toNat = 1698 →
    r.derive (OwnerAdmission.parentSeed (first s p a d) (second s p a d)) (byte (second s p a d) 9) =
      Address.margin s (OwnerAdmission.signer p [a,d]) (OwnerAdmission.acc p [a,d])
        (OwnerPair.program p [a,d] len)

def clock (s : SvmState) : RiskWire.Clock := ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩

def Dispatched (len : Ptr) (ix : Bytes) (m : Raw) (time : Int) : Prop :=
  (len = 8 ∧ ix = OwnerRetire.closeTag ∧ BankPolicy.empty m) ∨
  (len = 49 ∧ ix.take 8 = OwnerGrant.tag ∧ BankMandate.legitimate (BankMandate.decodeAt ix 8) m time)

def Admitted (s : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop :=
  let m := second s p a d
  a.isDup = false ∧ d.isDup = false ∧ d.dataLen.toNat = 1698 ∧
  OwnerContract.Active r (first s p a d) m ∧ BankPolicy.room m ∧
  Dispatched len (message s p [a,d] len) m (clock s).time

variable (h : Context s p a d len r)
include h

theorem invocation (one : a.isDup = false) (two : d.isDup = false) (size : d.dataLen.toNat = 1698) :
    Invocation s p a d len r :=
  ⟨h.wire,one,two,size,h.program,h.aligned,h.service one two size⟩

theorem committed (op : Owner.entry p s = .ok () t) :
    Admitted s p a d len r := by
  obtain ⟨one,two,_,_,size⟩ := BankShape.headers h.wire op
  have link := invocation h one two size
  refine ⟨one,two,size,?_⟩
  rcases BankSelector.selected link op with ⟨rfl,tag⟩ | ⟨rfl,tag⟩
  · obtain ⟨active,empty,room⟩ := (BankPolicy.retire link tag).mp ⟨t,op⟩
    exact ⟨active,room,.inl ⟨rfl,tag,empty⟩⟩
  · obtain ⟨active,valid,room⟩ := (BankPolicy.grant (now := clock s) link tag rfl).mp ⟨t,op⟩
    exact ⟨active,room,.inr ⟨rfl,tag,valid⟩⟩

theorem decision :
    GovernProof.Success (Owner.entry p s) ↔ Admitted s p a d len r := by
  constructor
  · rintro ⟨_,op⟩
    exact committed h op
  rintro ⟨one,two,size,active,room,dispatched⟩
  have link := invocation h one two size
  rcases dispatched with ⟨rfl,tag,empty⟩ | ⟨rfl,tag,valid⟩
  · exact (BankPolicy.retire link tag).mpr ⟨active,empty,room⟩
  · exact (BankPolicy.grant (now := clock s) link tag rfl).mpr ⟨active,valid,room⟩

theorem refused :
    (¬ Admitted s p a d len r) ↔
      ∃ code scratch, Owner.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Owner.entry p s) = s := by
  constructor
  · exact fun denied => BankShape.rollback (mt (decision h).mp denied)
  · rintro ⟨code,u,err,_⟩ yes
    obtain ⟨_,ok⟩ := (decision h).mpr yes
    rw [ok] at err
    contradiction

end Program.BankCalls
