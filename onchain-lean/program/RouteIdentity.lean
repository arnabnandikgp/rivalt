import RouteRule

namespace Program.RouteIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open RouteRule (Judges wordLoad halfLoad intLoad byteLoad)
variable {s : SvmState} {p a b x m now : Ptr} {ix : Bytes} {signing market ma : Raw} {actor : Key}

theorem domain (im : BytesAt s p ix) (len : 39 ≤ ix.length)
    (sa : BytesAt s a signing.data) (saLen : 76 ≤ signing.data.length)
    (mb : BytesAt s b market.data) (mbLen : 46 ≤ market.data.length) :
    Judges s (RouteCheck.domain p a b) (RouteRule.Domain ix signing market) := by
  have here : AccountImage.KeyAt s p (BitVec.ofNat 256 (Wire.read ix 0 32)) := by
    have k := AccountImage.asKey (m := { signing with data := ix }) im 0 (by change 32 ≤ ix.length;omega)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at k
    exact k
  have there : AccountImage.KeyAt s (a+42) (key signing 42) :=
    AccountImage.asKey sa 42 (by omega)
  have schema : s.readU8 (p+32) = PlaceShape.bit ix 32 := PlaceShape.byteAt im 32 (by omega)
  have version : (s.readU16 (p+33)).toNat = Wire.read ix 33 2 :=
    OwnerRead.read16 im 33 (by omega)
  have configured : (s.readU16 (a+74)).toNat = Wire.read signing.data 74 2 :=
    OwnerRead.read16 sa 74 saLen
  have wanted : (s.readU32 (p+35)).toNat = Wire.read ix 35 4 := read32 im 35 len
  have listed : (s.readU32 (b+42)).toNat = Wire.read market.data 42 4 := read32 mb 42 mbLen
  rw [RouteCheck.domain]
  constructor
  all_goals
    intro h
    rw [bind (FundReportInput.same here there),bind (byteLoad ..),bind (halfLoad ..),
      bind (halfLoad ..),bind (intLoad ..),bind (intLoad ..)]
    simp only [SolanaM.require,Bool.and_eq_true,beq_iff_eq,schema,← UInt16.toNat_inj,
      show (7:UInt16).toNat = 7 by rfl,version,configured,← UInt32.toNat_inj,wanted,listed,and_assoc]
    unfold RouteRule.Domain at h
    first | rw [ite_eq_left h]; rfl | rw [ite_eq_right h]; rfl

theorem rights (signer : AccountImage.KeyAt s x actor)
    (im : BytesAt s m ma.data) (len : 150 ≤ ma.data.length) :
    Judges s (RouteCheck.rights x m now) (RouteRule.Authority actor ma now.toBitVec.toInt) := by
  have owner : AccountImage.KeyAt s (m+42) (key ma 42) := AccountImage.asKey im 42 (by omega)
  have delegate : AccountImage.KeyAt s (m+109) (key ma 109) := AccountImage.asKey im 109 (by omega)
  have expiry : s.readU64 (m+141) = word ma 141 := OwnerRead.wordAt im 141 (by omega)
  have flags : s.readU8 (m+149) = byte ma 149 := AccountImage.asByte im 149 len
  have kind : s.readU8 (m+79) = byte ma 79 := AccountImage.asByte im 79 (by omega)
  constructor
  all_goals
    intro h
    rw [RouteCheck.rights,bind (FundReportInput.same signer owner),
      bind (FundReportInput.same signer delegate),bind (wordLoad ..),
      bind (byteLoad ..),bind (byteLoad ..)]
    simp only [SolanaM.require,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,
      FundFresh.less,kind,flags,expiry,and_assoc]
    unfold RouteRule.Authority at h
    first | rw [ite_eq_left h]; rfl | rw [ite_eq_right h]; rfl

end Program.RouteIdentity
