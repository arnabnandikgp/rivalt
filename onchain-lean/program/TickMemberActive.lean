import TickMemberFrame

namespace Program.TickMemberActive
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents TickMemberFunds TickMemberWeight
open TickMemberFrame
open WideDivide (pack)

def active (dst p r q cash fraction : Ptr) : SolanaM Unit := do
  Wide.set (dst+27) q (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)
  calculate dst cash fraction
  compute dst p r

def signedLot (q : Ptr) :=
  WideValue.join q (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)

theorem quantity (q : Ptr) : signedLot q = pack (TickIndex.lots q) := by
  have cap := q.toNat_lt
  simp only [signedLot,TickIndex.lots,WideValue.join,ge_iff_le,UInt64.le_iff_toNat_le,
    show (0x8000000000000000:Ptr).toNat = 2^63 by rfl,pack]
  split <;> split <;> simp only [UInt64.toNat_zero,
    show (0xffffffffffffffff:UInt64).toNat = 2^64-1 by rfl] <;> omega

structure Fields (s : SvmState) (dst : Ptr) (x : Venue.Tick.Member) : Prop where
  qty : value s (dst+27) = pack x.q
  weight : value s (dst+43) = pack x.weight
  cash : value s (dst+59) = pack x.cash

variable {s t : SvmState} {dst p r q cash fraction : Ptr} {l : Rivalt.Risk.Leg}

theorem run (room : Room s dst) (sep : Separate s p r) (h : Words s dst p r l)
    (ok : allowed cash fraction) (qty : TickIndex.lots q = l.q) :
    ∃ t, active dst p r q cash fraction s = .ok () t ∧ Frame s t dst 16 ∧
      Fields t dst (member l cash fraction) ∧ t.readU64 (dst+75) = s.readU64 (dst+75) := by
  have cap := room.endPos
  have above := room.above
  have q27 : (dst+27).toNat = dst.toNat+27 := upper dst cap 27 (by decide)
  have w43 : (dst+43).toNat = dst.toNat+43 := upper dst cap 43 (by decide)
  have c59 : (dst+59).toNat = dst.toNat+59 := upper dst cap 59 (by decide)
  have fq : Fits (dst+27) := by unfold Fits;omega
  obtain ⟨u,one,a⟩ := WideOperation.set s fq q
    (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)
  change Stored s u (dst+27) (signedLot q) at a
  rw [quantity,qty] at a
  have frameQ : Frame s u dst 0 := wide a (by omega) (by omega)
  have space : Room u dst := ⟨by rw [a.level];exact room.room,by rw [a.level];exact above,cap⟩
  obtain ⟨v,two,b⟩ := TickMemberFunds.run space ok
  have frameC : Frame u v dst 16 :=
    ⟨b.level,b.quiet,fun i hi out => b.keep i hi (by unfold Outside inSpanNat;omega)⟩
  have first := compose frameQ frameC
  obtain ⟨z,three,c⟩ := TickMemberWeight.run cap (words first sep h) ok b.val
  have frameW : Frame v z dst 0 := wide c (by omega) (by omega)
  refine ⟨z,?_,compose first frameW,⟨?_,c.eq,?_⟩,?_⟩
  · rw [active,CollectSequence.bind one,CollectSequence.bind two,three]
  · rw [c.other fq (by unfold Apart;omega)]
    refine Eq.trans (unchanged fq ?_) a.eq
    intro i lo hi
    exact b.keep i (by rw [a.level];omega) (by unfold Outside inSpanNat;omega)
  · rw [c.other (by unfold Fits;omega : Fits (dst+59)) (by unfold Apart;omega),b.val]
    exact amount ok
  · have pos : (dst+75).toNat = dst.toNat+75 := upper dst cap 75 (by decide)
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j lo hi
    refine (c.keep j ?_).trans ((b.keep j (by rw [a.level];omega) ?_).trans (a.keep j ?_)) <;>
      unfold Outside inSpanNat <;> omega

end Program.TickMemberActive
