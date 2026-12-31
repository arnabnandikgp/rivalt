import TickInspect

namespace Program.TickOldCell
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage Governance
open CollectTable CollectView TickCell TickInspect

/-! Bind the generation saved from the old execution record to the
generation in precisely the selected page cell. -/
def saved (s : SvmState) (ctx rec : Ptr) :=
  s.writeU64 (ctx+240+19) (s.readU64 (rec+100))

def prior (e : Env) (r l : Raw) (loc : Venue.Tick.Location) (xs : List Raw)
    (a : Raw) (q : Int) (g : Nat) :=
  ∃ c, Venue.Tick.find e l (read r.data 79 2) loc xs = some (a,c) ∧
    valid c q ∧ c.generation = g ∧ 0 < c.count

variable {s w : SvmState} {ctx rec : Ptr} {e : Env} {r l a : Raw}
    {loc : Venue.Tick.Location} {xs : List Raw} {used : List Key} {k : Key}

theorem key (h : TickVisit.Inputs w ctx rec (ctx+240) e r l loc xs used k) :
    Venue.Tick.pageKey e l (read r.data 79 2) loc = some k := by
  have hi := h.view.hi
  obtain ⟨t,_,_,_,op⟩ := TickAddress.returned h.room h.view.lo (by omega) h.key
  change (e.derive (TickHeader.seeds l (read r.data 79 2) loc)).map _ = _
  rw [h.bump t op]
  rfl

theorem host (h : TickVisit.Inputs w ctx rec (ctx+240) e r l loc xs used k)
    (sel : RiskWire.lookup xs k = some a) (off : loc.offset < 64) (q : Int) (g : Nat) :
    prior e r l loc xs a q g ↔ TickHeader.accepts e a l (read r.data 79 2) loc ∧
      occupied a loc.offset ∧ valid (entry a loc.offset) q ∧
      (entry a loc.offset).generation = g ∧ 0 < (entry a loc.offset).count := by
  unfold prior Venue.Tick.find
  rw [key h]
  have someBind {α β : Type} (x : α) (f : α → Option β) : (some x >>= f) = f x := rfl
  simp only [someBind,sel]
  change (∃ c, (Venue.Tick.page e l (read r.data 79 2) loc a >>= fun y => some (a,y)) =
    some (a,c) ∧ valid c q ∧ c.generation = g ∧ 0 < c.count) ↔ _
  cases eq : Venue.Tick.page e l (read r.data 79 2) loc a with
  | none =>
    have bad : ¬ (TickHeader.accepts e a l (read r.data 79 2) loc ∧ occupied a loc.offset) := by
      intro good
      have yes := (TickCell.host (e := e) (l := l) (shard := read r.data 79 2) (a := a)
        h.signed off (entry a loc.offset)).mpr ⟨good.1,good.2,rfl⟩
      rw [eq] at yes
      contradiction
    exact iff_of_false (by simp) (fun pass => bad ⟨pass.1,pass.2.1⟩)
  | some x =>
    obtain ⟨head,bit,rfl⟩ := (TickCell.host h.signed off x).mp eq
    simp [head,bit]

theorem missing (h : TickVisit.Inputs (saved s ctx rec) ctx rec (ctx+240) e r l loc xs used k)
    (miss : RiskWire.lookup xs k = none) :
    Venue.Tick.find e l (read r.data 79 2) loc xs = none ∧
      ∃ t, TickPriorPage.loaded ctx rec (ctx+240) s = .err 6022 t := by
  obtain ⟨u,absent,_⟩ := TickVisit.missing h miss
  refine ⟨by simp [Venue.Tick.find,key h,miss],u,?_⟩
  rw [TickPriorPage.loaded,CollectSequence.bind
    (show loadU64 rec 100 s = .ok (s.readU64 (rec+100)) s by rfl),CollectSequence.bind
    (show storeU64 (ctx+240) 19 (s.readU64 (rec+100)) s = .ok () (saved s ctx rec) by rfl),
    CollectSequence.refused absent]

theorem foundAt (h : TickVisit.Inputs (saved s ctx rec) ctx rec (ctx+240) e r l loc xs used k)
    (sel : RiskWire.lookup xs k = some a) (sz : a.data.length = 4393)
    (window : ∀ acc, TickVisit.Selected (saved s ctx rec) ctx xs a acc →
      GovernInput.Image (input (saved s ctx rec)) acc a → acc.toNat+4481 < 2^64)
    (off : loc.offset < 64) (stack : 240 ≤ s.stackSp.toNat) (hi : ctx.toNat+432 ≤ 2^64) :
    ∃ acc t, TickVisit.Selected (saved s ctx rec) ctx xs a acc ∧
      GovernInput.Image (input t) acc a ∧ View t ctx xs (k :: used) ∧
      Effect (saved s ctx rec) t ctx 240 ∧
      ∀ u, TickPriorPage.loaded ctx rec (ctx+240) s = .ok () u ↔
        prior e r l loc xs a (signLot s (ctx+240)) (s.readU64 (rec+100)).toNat ∧
          u = t.writeU64 (ctx+416) (AccountView.dataPtr acc) := by
  let w := saved s ctx rec
  have lo : s.stackSp.toNat ≤ ctx.toNat := h.view.lo
  have sp : w.stackSp = s.stackSp := rfl
  obtain ⟨acc,v,picked,im,vw,eff,page⟩ := TickVisit.foundAt h sel sz window
  have depth : v.stackSp.toNat+128 = s.stackSp.toNat := eff.level
  have vlow := vw.lo
  have vhigh := vw.hi
  have raw := image im (by omega)
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have mem : BytesAt v (ctx+240) (TickLocationImage.locationBytes loc) :=
    FundEvent.move h.data (fun j ge _ => eff.keep j (by rw [sp];omega) (.inr (by omega)))
  have id := (TickPriorPage.read mem).2.2
  obtain ⟨t,fr,check⟩ := selected raw.bytes sz raw.above (by omega) off id
  have y : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  have z : (ctx+240+27).toNat = (ctx+240).toNat+27 :=
    u64_add_ofNat_toNat_noWrap (k := 27) (by omega)
  have signed : signLot v (ctx+240) = signLot s (ctx+240) := by
    unfold signLot
    apply congrArg
    apply WideMemory.unchanged (by unfold WideMemory.Fits;omega)
    intro j ge _
    exact (eff.keep j (by rw [sp];omega) (.inr (by omega))).trans
      (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega))
  have gen : t.readU64 (ctx+240+19) = s.readU64 (rec+100) := by
    have same : t.readU64 (ctx+240+19) = v.readU64 (ctx+240+19) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
    rw [same,TickVisit.generation eff h.view.lo hi,saved,SvmState.readU64_writeU64_same]
  let d := AccountView.dataPtr acc
  let p := ptr d loc.offset
  obtain ⟨cpos,cap,_,_⟩ := TickCell.room raw.bytes sz off
  have bound : d.toNat+4393 ≤ 2^64 := by rw [← sz];exact raw.bytes.fits
  have high : v.stackSp.toNat ≤ d.toNat := raw.above
  have room : Room v p 112 := by
    unfold p
    unfold d at bound high ⊢
    exact ⟨by omega,by omega,by omega⟩
  obtain ⟨count,generation⟩ := reads fr room
  have same := decoded raw.bytes sz off
  have num : (t.readU32 p).toNat = (entry a loc.offset).count :=
    (congrArg UInt32.toNat count).trans (congrArg Venue.Tick.Cell.count same)
  have old : (t.readU64 (p+4)).toNat = (entry a loc.offset).generation :=
    (congrArg UInt64.toNat generation).trans (congrArg Venue.Tick.Cell.generation same)
  have agrees : t.readU64 (p+4) = t.readU64 (ctx+240+19) ↔
      (entry a loc.offset).generation = (s.readU64 (rec+100)).toNat := by
    rw [← UInt64.toNat_inj,gen,old]
  have live : 0 < t.readU32 p ↔ 0 < (entry a loc.offset).count := by
    rw [UInt32.lt_iff_toNat_lt,num];rfl
  have quiet := CollectView.same fr ctx
  refine ⟨acc,t,picked,moved (quiet.above vlow vhigh) im,advance vw fr,chain eff quiet,?_⟩
  intro u
  rw [TickPriorPage.cell,host h sel off]
  constructor
  · rintro ⟨b,v',c,t',op,cell,eq,nz,last⟩
    obtain ⟨hdr,hb,hv⟩ := (page b v').mp op
    subst b v'
    obtain ⟨bit,valid,hc,ht⟩ := (check c t').mp cell
    subst c t'
    rw [signed] at valid
    exact ⟨⟨hdr,bit,valid,agrees.mp eq,live.mp nz⟩,last⟩
  · rintro ⟨⟨hdr,bit,valid,eq,nz⟩,last⟩
    rw [← signed] at valid
    exact ⟨d,v,p,t,(page d v).mpr ⟨hdr,rfl,rfl⟩,(check p t).mpr ⟨bit,valid,rfl,rfl⟩,
      agrees.mpr eq,live.mpr nz,last⟩

theorem found (h : TickVisit.Inputs (saved s ctx rec) ctx rec (ctx+240) e r l loc xs used k)
    (sel : RiskWire.lookup xs k = some a) (sz : a.data.length = 4393)
    (window : ∀ acc, GovernInput.Image (input (saved s ctx rec)) acc a → acc.toNat+4481 < 2^64)
    (off : loc.offset < 64) (stack : 240 ≤ s.stackSp.toNat) (hi : ctx.toNat+432 ≤ 2^64) :
    ∃ acc t, GovernInput.Image (input t) acc a ∧ View t ctx xs (k :: used) ∧
      Effect (saved s ctx rec) t ctx 240 ∧
      ∀ u, TickPriorPage.loaded ctx rec (ctx+240) s = .ok () u ↔
        prior e r l loc xs a (signLot s (ctx+240)) (s.readU64 (rec+100)).toNat ∧
          u = t.writeU64 (ctx+416) (AccountView.dataPtr acc) := by
  obtain ⟨acc,t,_,post⟩ := foundAt h sel sz (fun acc _ => window acc) off stack hi
  exact ⟨acc,t,post⟩

end Program.TickOldCell
