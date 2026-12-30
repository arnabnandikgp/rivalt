import LaneCashFields

namespace Program.LaneCashMemberWords
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (Plan)
open LaneCashClaimBody (values)
open WideMemory (value)
open WideDivide (pack)
variable {s : SvmState} {ip b n : Ptr} {plan : Plan} {f c q : Ptr}

theorem encoded (x : Int) : decode (Cross.enc 16 x) = pack x := by
  change decode (encode 16 (pack x)) = _
  exact roundTrip _ _ (by unfold pack;omega)

theorem group (im : BytesAt s q (values plan)) :
    value s q = pack plan.position.checkpoint ∧
    value s (q+16) = pack plan.position.trading ∧
    value s (q+32) = pack plan.position.funding := by
  let f := Cross.enc 16 plan.position.funding
  let c := Cross.enc 16 plan.position.checkpoint
  let b := Cross.enc 16 plan.position.trading
  have cLen : c.length = 16 := width ..
  have bLen : b.length = 16 := width ..
  have fLen : f.length = 16 := width ..
  have sz : (values plan).length = 48 := by simp [values,Cross.enc,width]
  have front : value s q = read (c ++ b ++ f) 0 16 := by
    have eq := WideMemory.read im 0 (by omega)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
    exact eq
  have middle : value s (q+16) = read (c ++ b ++ f) 16 16 :=
    WideMemory.read im 16 (by omega)
  have last : value s (q+32) = read (c ++ b ++ f) 32 16 :=
    WideMemory.read im 32 (by omega)
  have rest : (c ++ b ++ f).drop 16 = b ++ f := by
    rw [List.append_assoc,← cLen,List.drop_left]
  have endAt : (c ++ b ++ f).drop 32 = f := by
    rw [show 32 = (c ++ b).length by simp [cLen,bLen],List.drop_left]
  rw [front,middle,last,Wire.read,Wire.read,Wire.read,List.drop_zero,rest,endAt,List.append_assoc,
    List.take_of_length_le (show f.length ≤ 16 by omega)]
  rw [show (c ++ (b ++ f)).take 16 = c by rw [← cLen,List.take_left],
    show (b ++ f).take 16 = b by rw [← bLen,List.take_left]]
  exact ⟨encoded _,encoded _,encoded _⟩

theorem qty (raw : Raw) (sz : raw.data.length = 157) (im : BytesAt s ip raw.data) :
    TickIndex.lots (s.readU64 (ip+57)) = (Venue.Release.leg raw).q ∧
    (s.readU32 (ip+145) != 0) = (read raw.data 145 4 != 0) ∧
    value s (ip+65) = pack (Venue.Release.leg raw).basis := by
  have lots := OwnerDelegate.signedRead (read64 im 57 (by omega))
  have n : (s.readU32 (ip+145)).toNat = read raw.data 145 4 := read32 im 145 (by omega)
  refine ⟨?_,?_,CollectPending.packed s _ (FundSigned.decode im 65 (by omega))⟩
  · rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,show UInt64.ofNat 57 = 57 by rfl] at lots
    change TickIndex.lots _ = RiskWire.signed raw.data 57 8
    unfold TickIndex.lots
    split <;> split at lots <;> omega
  · apply Bool.eq_iff_iff.mpr
    simp only [bne_iff_ne,ne_eq,← UInt32.toNat_inj,UInt32.toNat_zero,n]

end Program.LaneCashMemberWords
