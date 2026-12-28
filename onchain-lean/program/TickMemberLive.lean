import TickMemberActive

namespace Program.TickMemberLive
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents OwnerImage TickMemberFunds
open TickMemberWeight TickMemberFrame TickMemberActive

structure Live (l : Rivalt.Risk.Leg) (width : Ptr) : Prop where
  size : 0 < l.q.natAbs ∧ l.q.natAbs ≤ 100000000
  widthOk : 0 < width.toNat ∧ width.toNat ≤ 1000000000000000
  bound : small l

def live (dst p r q cash fraction width : Ptr) : SolanaM Unit := do
  active dst p r q cash fraction
  Tick.locate dst width

structure Output (s t : SvmState) (dst width : Ptr) (x : Venue.Tick.Member) : Prop where
  frame : Frame s t dst 96
  data : Fields t dst x
  loc : BytesAt t dst (TickLocationImage.locationBytes (Venue.Tick.atTick x width.toNat))
  whole : t.readU64 (dst+75) = s.readU64 (dst+75)

variable {s t : SvmState} {dst p r q cash fraction width : Ptr} {l : Rivalt.Risk.Leg}

theorem linked (ok : allowed cash fraction) (h : Live l width)
    (data : Fields s dst (member l cash fraction)) :
    TickIndex.Linked s dst width (member l cash fraction) := by
  refine ⟨?_,?_,h.size,h.widthOk⟩
  · have qty : value s (dst+27) = WideDivide.pack l.q := data.qty
    have mag := h.size.2
    change TickIndex.lots _ = l.q
    unfold TickIndex.lots
    rw [low,qty]
    unfold WideDivide.pack
    by_cases lt : (l.q % 2^128).toNat%2^64 < 2^63
    · rw [ite_eq_left lt]; omega
    · rw [ite_eq_right lt]; omega
  · rw [data.weight,FundSigned.representable _ (representable ok h.bound)]

theorem located {x : Venue.Tick.Member} (room : TickScratch.Space s dst)
    (cap : dst.toNat+83 ≤ 2^64) (h : TickIndex.Linked s dst width x)
    (data : Fields s dst x) (pass : Tick.locate dst width s = .ok () t) :
    Frame s t dst 80 ∧ Fields t dst x ∧ t.readU64 (dst+75) = s.readU64 (dst+75) := by
  obtain ⟨_,_,level,quiet,keep⟩ := TickLocationImage.image room h pass
  have above := room.above
  have after (n : Nat) (lo : 27 ≤ n) (hi : n ≤ 59) :
      value t (dst+UInt64.ofNat n) = value s (dst+UInt64.ofNat n) := by
    have pos := upper dst cap n (by omega)
    apply unchanged (by unfold Fits;omega)
    intro i l r
    exact keep i (by omega) (by unfold inSpanNat;omega)
  refine ⟨⟨level,quiet,fun i hi out => keep i hi (by unfold inSpanNat;omega)⟩,
    ⟨(after 27 (by decide) (by decide)).trans data.qty,
      (after 43 (by decide) (by decide)).trans data.weight,
      (after 59 (by decide) (by decide)).trans data.cash⟩,?_⟩
  have addr : (dst+75).toNat = dst.toNat+75 := upper dst cap 75 (by decide)
  apply MemBytes.readU64_of_mem_eq (by omega)
  intro i lo hi
  exact keep i (by omega) (by unfold inSpanNat;omega)

theorem decision (room : Room s dst) (sep : Separate s p r) (h : Words s dst p r l)
    (ok : allowed cash fraction) (qty : TickIndex.lots q = l.q) (a : Live l width) :
    let x := member l cash fraction
    let loc := Venue.Tick.atTick x width.toNat
    (TickLocate.valid loc → ∃ t, live dst p r q cash fraction width s = .ok () t ∧
      Output s t dst width x) ∧
    (¬ TickLocate.valid loc → ∃ t, live dst p r q cash fraction width s = .err 6021 t) := by
  obtain ⟨u,op,f,data,cashKept⟩ := TickMemberActive.run room sep h ok qty
  have cap := room.endPos
  have above := room.above
  have level := f.level
  have enough := room.room
  have space : TickScratch.Space u dst := ⟨by omega,by omega,by omega⟩
  have link := linked ok a data
  obtain ⟨v,out,pass,stop⟩ := TickLocate.decision space link
  rw [live,CollectSequence.bind op]
  constructor
  · intro fit
    have run := pass fit
    obtain ⟨g,fields,whole⟩ := located space cap link data run
    exact ⟨_,run,compose f g,fields,(TickLocationImage.image space link run).2.1,whole.trans cashKept⟩
  · intro bad
    exact ⟨_,stop bad⟩

end Program.TickMemberLive
