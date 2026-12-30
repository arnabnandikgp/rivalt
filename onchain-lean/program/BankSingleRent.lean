import BankSetupLedger

namespace Program.BankSingleRent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankSetupLedger
variable {o a y out : Raw} {r : Rent.Schedule} {e : Env} {n : Nat} {x z : UInt64}
    {pre post : List Raw} {coins : List Nat}

/-- Between payer and destination, existing accounts may change their
data (a directory bit, for example). None is a second rent recipient. -/
inductive Stable : List Raw → List Raw → List Nat → Prop where
  | nil : Stable [] [] []
  | cons {a b : Raw} {x : UInt64} {as bs : List Raw} {cs : List Nat}
      (key : b.account.key = a.account.key) (owner : b.account.program = a.account.program)
      (tail : Stable as bs cs) : Stable (a::as) (b::bs) (x.toNat::cs)

theorem lengths (stable : Stable pre post coins) :
    pre.length = post.length ∧ coins.length = pre.length := by
  induction stable with
  | nil => exact ⟨rfl,rfl⟩
  | cons _ _ _ ih => simp [ih.1,ih.2]

theorem keep (stable : Stable pre post coins) (payer : Key)
    (xs ys : List Raw) (zs : List Nat) (plan : Rent.Plan)
    (ok : Rent.collect r e.runtime payer xs ys zs = some plan) :
    Rent.collect r e.runtime payer (pre ++ xs) (post ++ ys) (coins ++ zs) =
      some {plan with balances := coins ++ plan.balances} := by
  induction stable with
  | nil => exact ok
  | @cons a b x as bs cs key owner _ ih =>
    have free : Rent.charge r e.runtime payer a b x.toNat = some (0,[]) := by
      simp [Rent.charge,key,owner,guard,show x.toNat < 18446744073709551616 from x.toNat_lt]
    simp [Rent.collect,free,ih]

variable (profile : Profile r e o x.toNat) (target : Target r o a y n)
include profile target

theorem plan (z : UInt64) (op : Engine.Entry) (stable : Stable pre post coins)
    (alloc : Rent.allocations op.name = [(pre.length+1,n)]) (kind : op.name ≠ "initialize_domain") :
    Rent.steps r e.runtime op (o :: (pre ++ [a,y])) (x.toNat :: (coins ++ [0,z.toNat])) =
      some [charge r e o a n] := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := target.ready
  simp [Creation.payer] at payer
  have zero : (coins ++ [0,z.toNat])[pre.length]? = some 0 := by
    rw [← (lengths stable).2,List.getElem?_append_right (by omega),Nat.sub_self];rfl
  simp [Rent.steps,alloc,charge,List.mapM_cons,kind,payer.1.1.1,payer.1.1.2,
    profile.payer,profile.ordinary,profile.empty,target.distinct,writable,owner,empty,exe,
    target.price,target.bounded,guard,zero]

theorem settled (z : UInt64) (stable : Stable pre post coins)
    (length : out.data.length = n) (key : out.account.key = a.account.key)
    (prog : out.account.program = e.runtime.clearing) (paid : Rent.minimum r n ≤ x.toNat)
    (small : n < 2^64) :
    Rent.settle r e.runtime (o :: (pre ++ [a,y])) (o :: (post ++ [out,y]))
      (x.toNat :: (coins ++ [0,z.toNat])) =
      some ((x.toNat-Rent.minimum r n) :: (coins ++ [Rent.minimum r n,z.toNat]),
        [(charge r e o a n).call]) := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := target.ready
  simp [Creation.payer] at payer
  have fits (v : UInt64) : v.toNat < 18446744073709551616 := v.toNat_lt
  have last : Rent.collect r e.runtime o.account.key [a,y] [out,y] [0,z.toNat] =
      some ⟨Rent.minimum r n,[Rent.minimum r n,z.toNat],[(charge r e o a n).call]⟩ := by
    simp [Rent.collect,Rent.charge,Rent.create,charge,guard,key,prog,length,
      show (0#256) ≠ e.runtime.clearing from profile.clearing.symm,profile.token,fits,
      target.distinct,target.price,target.bounded,owner,writable,exe,empty,small]
  have all := keep stable _ _ _ _ _ last
  simp [Rent.settle,all,fits,guard,paid,profile.payer,profile.empty,profile.ordinary,
    payer.1.1.1,payer.1.1.2]

/-- Bank settlement can still refuse because paying rent leaves a positive
non-exempt remainder. In that case only the attempted call survives. -/
theorem final (z : UInt64) (stable : Stable pre post coins)
    (length : out.data.length = n) (key : out.account.key = a.account.key)
    (prog : out.account.program = e.runtime.clearing) (paid : Rent.minimum r n ≤ x.toNat)
    (small : n < 2^64) (events : List Bytes) :
    let old := o :: (pre ++ [a,y])
    let prior := x.toNat :: (coins ++ [0,z.toNat])
    let step := charge r e o a n
    let done : Engine.Report := ⟨true,o :: (post ++ [out,y]),events,none⟩
    let next := (x.toNat-step.cost) :: (coins ++ [step.cost,z.toNat])
    Rent.finalize r e.runtime old prior [step] done =
      some (if Residual r x.toNat step.cost then ⟨done,next,[step.call],[step.call]⟩
        else ⟨Engine.stop old,prior,[],[step.call]⟩) := by
  have result := settled profile target z stable length key prog paid small
  exact BankSetupLedger.success (ss := [charge r e o a n])
    (report := ⟨true,o :: (post ++ [out,y]),events,none⟩) rfl target.price paid result

end Program.BankSingleRent
