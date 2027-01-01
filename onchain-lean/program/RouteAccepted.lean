import RouteTime

namespace Program.RouteAccepted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RouteRule (Judges Valid chain)
variable {s t : SvmState} {p a b x m r d gen slot now : Ptr} {ix msg : Bytes}
    {signing market ma record risk : Raw} {actor : Key} {packed : Bool}

structure Images (s : SvmState) (a b x m r d : Ptr)
    (signing market ma record risk : Raw) (actor : Key) : Prop where
  sign : BytesAt s a signing.data
  listed : BytesAt s b market.data
  actorKey : AccountImage.KeyAt s x actor
  parent : BytesAt s m ma.data
  execution : BytesAt s r record.data
  oracle : BytesAt s d risk.data
  signSize : 76 ≤ signing.data.length
  marketSize : 46 ≤ market.data.length
  marginSize : 150 ≤ ma.data.length
  recordSize : 124 ≤ record.data.length
  riskSize : 213 ≤ risk.data.length

theorem verify (im : BytesAt s p ix) (wide : 112 ≤ ix.length)
    (h : Images s a b x m r d signing market ma record risk actor) :
    Judges s (RouteCheck.verify p a b x m r d gen slot now)
      (Valid ix signing market ma record risk actor gen slot.toNat now.toBitVec.toInt) := by
  unfold RouteCheck.verify Valid
  apply chain (RouteIdentity.domain im (by omega) h.sign h.signSize h.listed h.marketSize)
  apply chain (RouteIdentity.rights h.actorKey h.parent h.marginSize)
  apply chain (RouteTime.current im (by omega) h.parent (by have := h.marginSize;omega)
    h.execution h.recordSize)
  exact RouteTime.window im wide h.oracle h.riskSize

theorem part (im : BytesAt s p msg) (i : Nat) (fit : i ≤ msg.length) :
    BytesAt s (PackedBytes.atOffset p i) (msg.drop i) := by
  constructor
  · have room := im.fits
    rw [PackedBytes.atOffset,UInt64.toNat_add,UInt64.toNat_ofNat',List.length_drop]
    have := Nat.mod_le (p.toNat+i%2^64) (2^64)
    have := Nat.mod_le i (2^64)
    omega
  · intro j hj
    have valid : i+j < msg.length := by rw [List.length_drop] at hj;omega
    rw [PackedBytes.atOffset,UInt64.add_assoc,← UInt64.ofNat_add,im.data _ valid,List.getElem_drop]

theorem placement (im : BytesAt s p msg) (fmt : PlaceShape.Format msg packed)
    (h : Images s a b x m r d signing market ma record risk actor) :
    Judges s (RouteCheck.verify (p+28) a b x m r d gen slot now)
      (Valid (msg.drop 28) signing market ma record risk actor gen slot.toNat now.toBitVec.toInt) := by
  have wide := PlaceShape.fits fmt
  exact verify (part im 28 (by omega)) (by rw [List.length_drop];omega) h

theorem termsAndRoute (im : BytesAt s p msg) (fmt : PlaceShape.Format msg packed)
    (h : Images s a b x m r d signing market ma record risk actor) :
    (PlaceWire.conditions p >>= fun _ =>
      RouteCheck.verify (p+28) a b x m r d gen slot now) s = .ok () t ↔
    (PlaceTerms.Policy msg ∧
      Valid (msg.drop 28) signing market ma record risk actor gen slot.toNat now.toBitVec.toInt) ∧
       t = s := by
  exact RestingRows.first (fun _ => PlaceTerms.commands im fmt)
    (RouteRule.result (placement im fmt h))

end Program.RouteAccepted
