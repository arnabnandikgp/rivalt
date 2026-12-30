import PlaceIsolated

namespace Program.PlaceBinding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RouteAccepted (Images)
open PlaceVector (Ready)
variable {s t : SvmState} {p a b x m r d slot now keyPtr posPtr ipPtr : Ptr} {msg : Bytes}
    {signing market ma record risk ip : Raw} {actor : Key} {packed : Bool}

def generation (msg : Bytes) := PlaceTerms.word msg 108

def Route (msg : Bytes) (signing market ma record risk : Raw) (actor : Key) (slot now : Ptr) :=
  RouteRule.Valid (msg.drop 28) signing market ma record risk actor
    (generation msg) slot.toNat now.toBitVec.toInt


theorem exactGeneration {gen : Ptr}
    (valid : RouteRule.Valid (msg.drop 28) signing market ma record risk actor gen
      slot.toNat now.toBitVec.toInt) : gen = generation msg ∧ gen ≠ 0 := by
  obtain ⟨_,_,eq,nz,_⟩ := valid.2.2.1
  rw [Wire.read,List.drop_drop] at eq
  constructor
  · rw [generation,PlaceTerms.word,Wire.read,← show 28+80 = 108 by rfl,eq,UInt64.ofNat_toNat]
  · rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega

theorem selected {lookup : SolanaM Ptr} {Spec : Ptr → Prop}
    (im : BytesAt s p msg) (fmt : PlaceShape.Format msg packed)
    (h : Images s a b x m r d signing market ma record risk actor)
    (len : ma.data.length = 1698)
    (derive : ∀ gen u, lookup s = .ok gen u ↔ Spec gen ∧ u = s) :
    PlacePosition.check p a b x m r d slot now packed lookup s = .ok () t ↔
      Ready ma packed ∧ PlaceTerms.Policy msg ∧ Spec (generation msg) ∧
      Route msg signing market ma record risk actor slot now ∧ t = s := by
  simp only [PlacePosition.check,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,start,v,policy,gen,w,step,guard⟩
    obtain ⟨ready,hu⟩ := (PlaceVector.ready h.parent len).mp start
    subst u
    obtain ⟨terms,hv⟩ := (PlaceTerms.commands im fmt).mp policy
    subst v
    obtain ⟨found,hw⟩ := (derive _ _).mp step
    subst w
    obtain ⟨valid,same⟩ := (RouteRule.result (RouteAccepted.placement im fmt h)).mp guard
    have eq := (exactGeneration valid).1
    subst gen
    exact ⟨ready,terms,found,valid,same⟩
  · rintro ⟨ready,terms,found,valid,same⟩
    exact ⟨s,(PlaceVector.ready h.parent len).mpr ⟨ready,rfl⟩,s,
      (PlaceTerms.commands im fmt).mpr ⟨terms,rfl⟩,_,s,(derive _ _).mpr ⟨found,rfl⟩,
      (RouteRule.result (RouteAccepted.placement im fmt h)).mpr ⟨valid,same⟩⟩

theorem cross (im : BytesAt s p msg) (fmt : PlaceShape.Format msg false)
    (h : Images s a b x m r d signing market ma record risk actor)
    (len : ma.data.length = 1698) (ml : 83 ≤ market.data.length)
    (name : AccountImage.KeyAt s keyPtr ma.account.key) :
    PlacePosition.check p a b x m r d slot now false (PlacePosition.cross keyPtr m r b) s = .ok () t ↔
      Ready ma false ∧ PlaceTerms.Policy msg ∧ PlaceCross.Bound ma record market (generation msg) ∧
      Route msg signing market ma record risk actor slot now ∧ t = s := by
  exact selected (Spec := PlaceCross.Bound ma record market) im fmt h len
    (fun _ _ => PlaceCross.cross h.parent len name h.execution h.recordSize h.listed ml)

theorem isolated (im : BytesAt s p msg) (fmt : PlaceShape.Format msg true)
    (h : Images s a b x m r d signing market ma record risk actor)
    (len : ma.data.length = 1698) (ml : 83 ≤ market.data.length)
    (name : AccountImage.KeyAt s keyPtr ma.account.key)
    (position : AccountImage.KeyAt s posPtr ip.account.key)
    (data : BytesAt s ipPtr ip.data) (width : ip.data.length = 157) :
    PlacePosition.check p a b x m r d slot now true (PlacePosition.isolated keyPtr posPtr ipPtr r b) s = .ok () t ↔
      Ready ma true ∧ PlaceTerms.Policy msg ∧
      (PlaceIsolated.Bound ma.account.key ip record market ∧ generation msg = word ip 129) ∧
      Route msg signing market ma record risk actor slot now ∧ t = s := by
  apply selected (Spec := fun gen =>
    PlaceIsolated.Bound ma.account.key ip record market ∧ gen = word ip 129) im fmt h len
  intro gen u
  rw [PlaceIsolated.isolated name position data width h.execution h.recordSize h.listed ml,and_assoc]

end Program.PlaceBinding
