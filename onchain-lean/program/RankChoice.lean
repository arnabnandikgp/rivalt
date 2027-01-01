import RankKeys

namespace Program.RankChoice
open LeanSVM LeanSVM.Verify
open RankKeys (keys)
open RankOrder (beats)
variable {buy : Bool}

/-- A comparison projects only the all-in amount and the signed order
of maker quantities. It makes no assertion about unseen quotes. -/
structure Offer where
  allIn : Ptr
  a : Ptr
  b : Ptr
  c : Ptr

def key (buy : Bool) (o : Offer) := keys buy o.allIn o.a o.b o.c
def ahead (buy : Bool) (i j : Offer) := beats (key buy i) (key buy j)
def improves (buy : Bool) (i j : Offer) :=
  RankOffer.better buy i.allIn j.allIn i.a i.b i.c j.a j.b j.c

variable {i j k : Offer}

theorem correct : improves buy i j = true ↔ ahead buy i j := RankKeys.correct

theorem injective (eq : key buy i = key buy j) : i = j := by
  obtain ⟨p,a,b,c⟩ := i
  obtain ⟨r,x,y,z⟩ := j
  simp only [key,keys,List.cons.injEq,and_true] at eq
  obtain ⟨pay,_,_,_,_,aEq,bEq,cEq⟩ := eq
  have pEq : p = r := by
    have := p.toNat_lt
    have := r.toNat_lt
    apply UInt64.toNat_inj.mp
    split at pay <;> omega
  rw [pEq,UInt64.toNat_inj.mp aEq,UInt64.toNat_inj.mp bEq,UInt64.toNat_inj.mp cEq]

theorem equal (ij : ¬ ahead buy i j) (ji : ¬ ahead buy j i) : i = j :=
  injective (buy:=buy) (RankOrder.equal rfl ij ji)

theorem trans (ij : ahead buy i j) (jk : ahead buy j k) : ahead buy i k :=
  RankOrder.trans ij jk

theorem asymmetric (ij : ahead buy i j) : ¬ ahead buy j i :=
  fun back => RankOrder.self _ (trans ij back)

theorem noBetter (ij : ¬ ahead buy i j) (jk : ¬ ahead buy j k) : ¬ ahead buy i k := by
  by_cases ji : ahead buy j i
  · exact fun ik => jk (trans ji ik)
  · rw [equal ij ji]
    exact jk

end Program.RankChoice
