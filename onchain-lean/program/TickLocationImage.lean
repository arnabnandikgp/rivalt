import TickLocate
import ObserveProject

namespace Program.TickLocationImage
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents TickIndex TickScratch TickLocate

def locationBytes (loc : Venue.Tick.Location) : Bytes :=
  [1,loc.side] ++ Cross.enc 8 loc.page ++ [UInt8.ofNat loc.offset] ++ encode 8 1

theorem location (loc : Venue.Tick.Location) (generation : Nat) :
    Venue.Tick.location loc generation = locationBytes loc ++ encode 8 generation := rfl

theorem length (loc : Venue.Tick.Location) : (locationBytes loc).length = 19 := by
  simp [locationBytes,Cross.enc,width]

variable {s t : SvmState} {m w : Ptr} {x : Venue.Tick.Member}

theorem writes (s : SvmState) (m : Ptr) (room : m.toNat+19 ≤ 2^64)
    (loc : Venue.Tick.Location) :
    StoreImage.Updated s (TickLocate.put s m loc) m (locationBytes loc) := by
  let xs := List.ofFn (fun i : Fin 19 => s.mem (m+UInt64.ofNat i.val))
  have size : xs.length = 19 := by simp [xs]
  have im : BytesAt s m xs := ⟨by rw [size]; exact room,by intro j h; simp only [xs,List.getElem_ofFn]⟩
  let pg := UInt64.ofNat (loc.page%2^64).toNat
  let off := UInt8.ofNat loc.offset
  have a := StoreImage.byte im 0 1 (by omega)
  have la := (overwrite xs [1] 0 (by rw [size];decide)).1
  have b := StoreImage.byte a.data 1 loc.side (by omega)
  have lb := (overwrite (Wire.put xs 0 [1]) [loc.side] 1 (by simp [la,size])).1
  have c := StoreImage.word b.data 2 pg (by omega)
  have lc := length64 (Wire.put (Wire.put xs 0 [1]) 1 [loc.side]) 2 pg (by omega)
  have d := StoreImage.byte c.data 10 off (by omega)
  have ld := (overwrite (write64 (Wire.put (Wire.put xs 0 [1]) 1 [loc.side]) 2 pg)
    [off] 10 (by simp [lc,lb,la,size])).1
  have e := StoreImage.word d.data 11 1 (by omega)
  have le := length64 (Wire.put (write64 (Wire.put (Wire.put xs 0 [1]) 1 [loc.side]) 2 pg)
    10 [off]) 11 1 (by omega)
  have total := StoreImage.compose (StoreImage.compose (StoreImage.compose
    (StoreImage.compose a b lb.symm) c lc.symm) d ld.symm) e le.symm
  unfold write64 at total
  rw [ObserveProject.adjacent _ _ _ 0 1 rfl (by omega),
      ObserveProject.adjacent _ _ _ 0 2 rfl (by omega),
      ObserveProject.adjacent _ _ _ 0 10 (by simp [width]) (by omega),
      ObserveProject.adjacent _ _ _ 0 11 (by simp [width]) (by omega)] at total
  have page : pg.toNat = (loc.page%2^64).toNat := by
    rw [show pg = UInt64.ofNat (loc.page%2^64).toNat by rfl,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega)]
  rw [page] at total
  have full : Wire.put xs 0 (locationBytes loc) = locationBytes loc := by
    simp [Wire.put,length,List.drop_eq_nil_of_le (by omega : xs.length ≤ 19)]
  have data : ([1] ++ [loc.side] ++ encode 8 (loc.page%2^64).toNat ++ [off] ++
      encode 8 (1:UInt64).toNat) = locationBytes loc := by
    simp only [locationBytes,Cross.enc,show (256: Int)^8 = 2^64 by decide,off]
    rfl
  rw [data,full] at total
  simp only [TickLocate.put,pg,off,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at total ⊢
  exact total

theorem image (room : Space s m) (h : Linked s m w x)
    (ok : Tick.locate m w s = .ok () t) :
    let loc := Venue.Tick.atTick x w.toNat
    valid loc ∧ BytesAt t m (locationBytes loc) ∧ t.stackSp.toNat+80 = s.stackSp.toNat ∧
      traceOf t = traceOf s ∧
      ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat → ¬ inSpanNat m 19 p → t.mem p = s.mem p := by
  have fit := (accepted room h).mp ⟨_,ok⟩
  obtain ⟨v,run,pass,_⟩ := decision room h
  rw [pass fit] at ok
  cases ok
  have bound := room.member
  have out := writes v m (by omega) (Venue.Tick.atTick x w.toNat)
  exact ⟨fit,out.data,run.level,out.quiet.trans run.quiet,
    fun p hi no => (out.frame p (by rw [length];exact no)).trans (run.keep p hi)⟩

end Program.TickLocationImage
