import CrossDeficitFinalize

namespace Program.CrossDeficitSerialized
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track step sequence session revision fits)
open CrossDeficitTable (encoded widthHeld)
open CrossDeficitPublish (Published)
variable {s t u : SvmState} {p ctx ma q : Ptr} {a : Track} {bytes updates : Bytes} {off len : Nat}

theorem splice (im : BytesAt s p bytes) (room : off+len ≤ bytes.length)
    (width : updates.length = len) (written : Output.Span t (p+UInt64.ofNat off) updates)
    (keep : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+bytes.length →
      (j.toNat < p.toNat+off ∨ p.toNat+off+len ≤ j.toNat) → t.mem j = s.mem j) :
    BytesAt t p (bytes.take off ++ updates ++ bytes.drop (off+len)) := by
  have cap := im.fits
  have first : (bytes.take off).length = off := by rw [List.length_take,Nat.min_eq_left (by omega)]
  have prefixSpan : Output.Span t p (bytes.take off) := by
    intro i hi
    have low : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [keep _ (by omega) (by omega) (.inl (by omega)),im.data _ (by omega),List.getElem_take]
  have tail : Output.Span t (p+UInt64.ofNat (off+len)) (bytes.drop (off+len)) := by
    intro i hi
    rw [List.length_drop] at hi
    have index : (p+UInt64.ofNat (off+len+i)).toNat = p.toNat+(off+len+i) :=
      u64_add_ofNat_toNat_noWrap (by omega)
    rw [UInt64.add_assoc,← UInt64.ofNat_add,keep _ (by omega) (by omega) (.inr (by omega)),
      im.data _ (by omega),List.getElem_drop]
  exact ⟨by rw [List.length_append,List.length_append,first,width,List.length_drop];omega,
    Output.join (by rw [List.length_append,first,width]) (Output.join first prefixSpan written) tail⟩

def payload (b : Bundle) (a : Track) := encode 8 (step b) ++ [0] ++ encoded a.markets

theorem size (b : Bundle) (a : Track) :
    (payload b a).length = 13+4*a.markets.length := by
  simp only [payload,encoded,List.length_append,width,widthHeld,List.length_cons,List.length_nil];omega

theorem layout (b : Bundle) (a : Track) :
    session b a = b.s.raw.data.take 90 ++ payload b a ++ b.s.raw.data.drop (90+(13+4*a.markets.length)) := by
  simp only [session,payload,encoded,List.append_assoc,← Nat.add_assoc]

theorem margin (out : Published s t ctx ma q b xs a)
    (im : BytesAt s ma b.ma.raw.data) (len : 162 ≤ b.ma.raw.data.length)
    (bound : ctx.toNat+256 ≤ ma.toNat)
    (apart : ma.toNat+b.ma.raw.data.length ≤ q.toNat) (top : q.toNat+103 < 2^64) :
    BytesAt t ma (revision b) := by
  have mm : (ma+101).toNat = ma.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have ss : (q+90).toNat = q.toNat+90 := u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  exact splice (off:=101) im (by omega : 101+8 ≤ b.ma.raw.data.length) (width ..) out.margin.data
    (fun j ge lt no => out.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))

end Program.CrossDeficitSerialized
