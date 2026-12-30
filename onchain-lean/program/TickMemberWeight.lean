import TickMemberFunds
import CollectContribution

namespace Program.TickMemberWeight
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents TickMemberFunds Portfolio
open WideDivide (pack)

def member (l : Rivalt.Risk.Leg) (cash fraction : Ptr) :=
  Venue.Tick.contribution l cash.toNat fraction.toNat

def small (l : Rivalt.Risk.Leg) :=
  l.basis.natAbs ≤ 10^32 ∧ l.trading.natAbs ≤ 2*10^32 ∧
  l.funding.natAbs ≤ 2*10^32 ∧ l.checkpoint.natAbs ≤ 10^32

theorem bounds {x : Row} (ok : Portfolio.valid x = true) : small x.leg ∧ small (settled x) := by
  obtain ⟨adm,_,pd⟩ := CollectContribution.pieces ok
  have product := (CollectAmounts.limits adm).1
  have leg := adm.leg
  simp only [validLeg,List.all_cons,List.all_nil,within,coefficientLimit,Bool.and_eq_true,
    decide_eq_true_eq] at leg pd
  unfold small settled
  simp only
  omega

def compute (dst p claims : Ptr) : SolanaM Unit := do
  Wide.sub (dst+43) (p+65) (dst+59)
  Wide.sub (dst+43) (dst+43) claims
  Wide.sub (dst+43) (dst+43) (claims+16)
  Wide.sub (dst+43) (dst+43) (claims+32)

structure Source (s : SvmState) (dst p : Ptr) (v : Int) : Prop where
  fits : Fits p
  outside : p.toNat+16 ≤ dst.toNat ∨ dst.toNat+83 ≤ p.toNat
  read : value s p = pack v

structure Words (s : SvmState) (dst p r : Ptr) (l : Rivalt.Risk.Leg) : Prop where
  basis : Source s dst (p+65) l.basis
  checkpoint : Source s dst r l.checkpoint
  trading : Source s dst (r+16) l.trading
  funding : Source s dst (r+32) l.funding

variable {s t : SvmState} {dst p r cash fraction : Ptr} {l : Rivalt.Risk.Leg}

theorem representable (ok : allowed cash fraction) (bound : small l) :
    (member l cash fraction).weight.natAbs < 2^127 := by
  obtain ⟨_,sum⟩ := ok
  obtain ⟨_,_,_,_⟩ := bound
  simp only [member,Venue.Tick.contribution,unit]
  unfold funds at sum
  omega

theorem amount (ok : allowed cash fraction) :
    funds cash fraction = pack (member l cash fraction).cash := by
  have lim := ok.2
  simp only [member,Venue.Tick.contribution,unit,pack]
  unfold funds at *
  omega

theorem run (room : dst.toNat+83 ≤ 2^64) (h : Words s dst p r l)
    (ok : allowed cash fraction) (payment : value s (dst+59) = funds cash fraction) :
    WideOperation.Writes s (compute dst p r) (dst+43) (pack (member l cash fraction).weight) := by
  have addr : (dst+43).toNat = dst.toNat+43 := u64_add_ofNat_toNat_noWrap (k := 43) (by omega)
  have fit : Fits (dst+43) := by unfold Fits;omega
  have preserved {t : SvmState} {a : Ptr} {v : Int} {n : Nat}
      (e : Stored s t (dst+43) n) (src : Source s dst a v) : value t a = pack v := by
    have := src.outside
    exact (e.other src.fits (by unfold Apart;omega)).trans src.read
  obtain ⟨a,one,first⟩ := WideOperation.sub s fit (p+65) (dst+59)
  rw [h.basis.read,payment,amount (l := l) ok,CollectAmounts.difference] at first
  obtain ⟨b,two,second⟩ := WideOperation.sub a fit (dst+43) r
  rw [first.eq,preserved first h.checkpoint,CollectAmounts.difference] at second
  obtain ⟨c,three,third⟩ := WideOperation.sub b fit (dst+43) (r+16)
  rw [second.eq,preserved (first.append second) h.trading,CollectAmounts.difference] at third
  obtain ⟨d,four,last⟩ := WideOperation.sub c fit (dst+43) (r+32)
  rw [third.eq,preserved ((first.append second).append third) h.funding,CollectAmounts.difference] at last
  have eq : l.basis - (member l cash fraction).cash - l.checkpoint - l.trading - l.funding =
      (member l cash fraction).weight := by simp only [member,Venue.Tick.contribution];omega
  rw [eq] at last
  refine ⟨d,?_,((first.append second).append third).append last⟩
  rw [compute]
  exact (bind_ok_iff ..).mpr ⟨(),_,one,(bind_ok_iff ..).mpr ⟨(),_,two,
    (bind_ok_iff ..).mpr ⟨(),_,three,four⟩⟩⟩

end Program.TickMemberWeight
