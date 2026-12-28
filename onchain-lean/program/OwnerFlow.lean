import OwnerPay

namespace Program.OwnerFlow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEvents OwnerErrors OwnerDual OwnerPay
open Venue.Owner (withWord)

/-! Cash always moves between the two supplied records. A second
margin advances its own revision. An isolated child keeps its generation. -/

def offset (pair : Bool) : Nat := if pair then 83 else 45
def kind (pair : Bool) : UInt64 := if pair then 3 else 2

def src (a c : Raw) (pair forward : Bool) :=
  if forward then word a 83 else word c (offset pair)

def dst (a c : Raw) (pair forward : Bool) :=
  if forward then word c (offset pair) else word a 83

def source (ma ip : Ptr) (pair forward : Bool) :=
  if forward then AccountView.dataPtr ma + 83 else AccountView.dataPtr ip + UInt64.ofNat (offset pair)

def target (ma ip : Ptr) (pair forward : Bool) :=
  if forward then AccountView.dataPtr ip + UInt64.ofNat (offset pair) else AccountView.dataPtr ma + 83

def revise (a : Raw) (cash seq : UInt64) := withWord (withWord a 83 cash) 101 seq

def update (c : Raw) (pair : Bool) (cash seq : UInt64) :=
  if pair then revise c cash seq else withWord c 45 cash

def run (ma ip n : Ptr) (pair forward : Bool) : SolanaM Unit := do
  Owner.move (source ma ip pair forward) (target ma ip pair forward) n
  Owner.bump (AccountView.dataPtr ma) 101
  if pair then
    Owner.bump (AccountView.dataPtr ip) 101
    send ma ip (kind pair) n forward
  else
    send ma ip (kind pair) n forward

def balances (s : SvmState) (ma ip l r : Ptr) (pair forward : Bool) :=
  (s.writeU64 (source ma ip pair forward) l).writeU64 (target ma ip pair forward) r

def afterCash (a : Raw) (l r : Ptr) (forward : Bool) :=
  withWord a 83 (if forward then l else r)

def afterOther (c : Raw) (l r : Ptr) (pair forward : Bool) :=
  withWord c (offset pair) (if forward then r else l)

theorem moved {s : SvmState} {ma ip : Ptr} {a c : Raw} {pair : Bool}
    (im : Both s s (AccountView.dataPtr ma) (AccountView.dataPtr ip) a.data c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = if pair then 1698 else 157)
    (l r : Ptr) (forward : Bool) :
    Both s (balances s ma ip l r pair forward) (AccountView.dataPtr ma) (AccountView.dataPtr ip)
      (afterCash a l r forward).data (afterOther c l r pair forward).data := by
  have fit : offset pair + 8 ≤ c.data.length := by cases pair <;> simp [offset] at * <;> omega
  cases forward
  · have right := rightStep im (StoreImage.word im.right _ l fit) (length64 _ _ _ fit)
    exact leftStep right (StoreImage.word right.left 83 r (by omega)) (length64 _ _ _ (by omega))
  · have left := leftStep im (StoreImage.word im.left 83 l (by omega)) (length64 _ _ _ (by omega))
    exact rightStep left (StoreImage.word left.right _ r fit) (length64 _ _ _ fit)

theorem moveStep {s : SvmState} {ma ip : Ptr} {a c : Raw} {pair : Bool}
    (im : Both s s (AccountView.dataPtr ma) (AccountView.dataPtr ip) a.data c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = if pair then 1698 else 157)
    (n : Ptr) (forward : Bool) :
    Owner.move (source ma ip pair forward) (target ma ip pair forward) n s =
    match Transfer.move Custody.limit (src a c pair forward) (dst a c pair forward) n with
    | none => .err 6009 s
    | some (l,r) => .ok () (balances s ma ip l r pair forward) := by
  have fit : offset pair + 8 ≤ c.data.length := by cases pair <;> simp [offset] at * <;> omega
  have first : s.readU64 (AccountView.dataPtr ma+83) = word a 83 := OwnerRead.wordAt im.left 83 (by omega)
  rw [OwnerProof.moveStep]
  cases forward <;> simp only [source,target,src,dst,balances,ite_true,Bool.false_eq_true,ite_false,
    first,OwnerRead.wordAt im.right _ fit] <;> rfl

theorem revision {s : SvmState} {m : Ptr} {a : Raw} {cash : Ptr}
    (im : OwnerImage.BytesAt s m (withWord a 83 cash).data) (ms : a.data.length = 1698) :
    s.readU64 (m+101) = word a 101 := by
  have len := length64 a.data 83 cash (by omega)
  have before : word (withWord a 83 cash) 101 = word a 101 := by
    simp only [word,withWord,disjoint64 a.data 83 cash (by omega) 101 8 (by decide)]
  exact (OwnerRead.wordAt im 101 (by simp only [withWord,len];omega)).trans before

theorem revised {a : Raw} (ms : a.data.length = 1698) (cash seq : Ptr) :
    (revise a cash seq).data.length = 1698 ∧ key (revise a cash seq) 10 = key a 10 ∧
    key (revise a cash seq) 42 = key a 42 ∧ word (revise a cash seq) 101 = seq ∧
    word (revise a cash seq) 83 = cash := by
  have first := length64 a.data 83 cash (by omega)
  have last := length64 (write64 a.data 83 cash) 101 seq (by omega)
  have keys (i : Nat) (le : i+32 ≤ 83) : key (revise a cash seq) i = key a i := by
    simp only [key,revise,withWord,disjoint64 (write64 a.data 83 cash) 101 seq (by omega) i 32
      (by omega),disjoint64 a.data 83 cash (by omega) i 32 (by omega)]
  have read := Venue.Owner.cashReadback a cash seq ms
  exact ⟨last.trans (first.trans ms),keys _ (by decide),keys _ (by decide),read.2.1,read.1⟩

theorem values {o a c : Raw} {pair : Bool}
    (ms : a.data.length = 1698) (cs : c.data.length = if pair then 1698 else 157)
    (owner : key a 42 = o.account.key) (seq gen l r : Ptr) (forward : Bool) :
    Values o a (revise a (if forward then l else r) seq)
      (update c pair (if forward then r else l) gen) (kind pair) seq l r forward := by
  obtain ⟨len,domain,name,rev,cash⟩ := revised ms (if forward then l else r) seq
  refine ⟨len,?_,domain,name.trans owner,rev,cash,?_⟩
  · cases pair
    · have fit : 45+8 ≤ c.data.length := by simp at cs; omega
      simp [update,withWord,kind,length64 _ _ _ fit,cs]
    · have size := (revised (a := c) cs (if forward then r else l) gen).1
      simp [update,kind,size]
  · cases pair
    · have fit : 45+8 ≤ c.data.length := by simp at cs; omega
      simp [update,withWord,word,kind,read_write64 _ _ _ fit]
    · exact (revised (a := c) cs (if forward then r else l) gen).2.2.2.2

def limits (a c : Raw) (pair forward : Bool) (n : Ptr) : List OwnerFault.Rule :=
  [(Transfer.allowed Custody.limit (src a c pair forward) (dst a c pair forward) n,.custom 6009),
    OwnerFault.revision a] ++ if pair then [OwnerFault.revision c] else []

def Outcome (s : SvmState) (ma ip : Ptr) (o a c : Raw) (slot n : Ptr) (pair forward : Bool)
    (step : SvmStep Unit) : Prop :=
  reason step = OwnerFault.first (limits a c pair forward n) ∧
  match step with
  | .err _ t => traceOf t = traceOf s
  | .ok _ post => ∃ l r seq gen,
      Transfer.move Custody.limit (src a c pair forward) (dst a c pair forward) n = some (l,r) ∧
      Transfer.next (word a 101) = some seq ∧
      (pair = true → Transfer.next (word c 101) = some gen) ∧
      OwnerTriple.Effects s post (AccountView.dataPtr ma) (AccountView.dataPtr ip)
        (revise a (if forward then l else r) seq) (update c pair (if forward then r else l) gen)
        [movement (event o a c slot (kind pair) n seq l r forward)]

theorem result {s t : SvmState} {ma ip slot : Ptr} {o a c : Raw} {used : Nat} {pair : Bool}
    (hdr : Headers s ma ip a c slot used) (multiple : used % 8 = 0)
    (top : t.stackSp.toNat + used = s.stackSp.toNat)
    (keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → t.mem z = s.mem z)
    (trace : traceOf t = traceOf s)
    (im : Both t t (AccountView.dataPtr ma) (AccountView.dataPtr ip) a.data c.data)
    (ms : a.data.length = 1698) (cs : c.data.length = if pair then 1698 else 157)
    (owner : key a 42 = o.account.key) (n : Ptr) (forward : Bool) :
    Outcome s ma ip o a c slot n pair forward (run ma ip n pair forward t) := by
  simp only [run,Bind.bind,SolanaM.bind,moveStep im ms cs]
  cases movement : Transfer.move Custody.limit (src a c pair forward) (dst a c pair forward) n with
  | none =>
    have bad : Transfer.allowed Custody.limit (src a c pair forward) (dst a c pair forward) n =
        false := by unfold Transfer.move at movement; split at movement <;> simp_all
    simp [Outcome,reason,limits,OwnerFault.first,bad,trace]
  | some lr =>
    obtain ⟨l,r⟩ := lr
    have good : Transfer.allowed Custody.limit (src a c pair forward) (dst a c pair forward) n =
        true := by unfold Transfer.move at movement; split at movement <;> simp_all
    have cash := moved im ms cs l r forward
    have old := revision (cash := if forward then l else r) cash.left ms
    simp only [OwnerProof.bumpStep,old]
    cases seq : Transfer.next (word a 101) with
    | none =>
      simp [Outcome,reason,limits,OwnerFault.first,good,OwnerFault.revision,seq]
      exact cash.quiet.trans trace
    | some v =>
      have len : (afterCash a l r forward).data.length = 1698 :=
        (length64 _ 83 _ (by omega)).trans ms
      have left := leftStep cash (StoreImage.word cash.left 101 v (by omega))
        (length64 _ _ _ (by omega))
      rw [show UInt64.ofNat 101 = 101 by rfl] at left
      cases pair
      · have vals := values (pair := false) (c := c) ms cs owner v 0 l r forward
        obtain ⟨post,step,eff⟩ := paid
          (u := (balances t ma ip l r false forward).writeU64 (AccountView.dataPtr ma+101) v)
          (x := revise a (if forward then l else r) v)
          (y := update c false (if forward then r else l) 0)
          hdr multiple top keep trace left vals n
        simp only [Bool.false_eq_true,ite_false,step]
        refine ⟨?_,l,r,v,0,movement,seq,by simp,eff⟩
        simp [reason,limits,OwnerFault.first,good,OwnerFault.revision,seq]
      · have oldC : _ = word c 101 :=
          revision (cash := if forward then r else l) left.right cs
        simp only [ite_true,SolanaM.bind,OwnerProof.bumpStep,oldC]
        cases gen : Transfer.next (word c 101) with
        | none =>
          simp [Outcome,reason,limits,OwnerFault.first,good,OwnerFault.revision,seq,gen]
          exact left.quiet.trans trace
        | some w =>
          have lenC : (afterOther c l r true forward).data.length = 1698 :=
            (length64 c.data 83 _ (by simp at cs;omega)).trans cs
          have right := rightStep left (StoreImage.word left.right 101 w (by omega))
            (length64 _ _ _ (by omega))
          rw [show UInt64.ofNat 101 = 101 by rfl] at right
          have vals := values (pair := true) (c := c) ms cs owner v w l r forward
          obtain ⟨post,step,eff⟩ := paid
            (u := ((balances t ma ip l r true forward).writeU64 (AccountView.dataPtr ma+101) v).writeU64
              (AccountView.dataPtr ip+101) w)
            (x := revise a (if forward then l else r) v)
            (y := update c true (if forward then r else l) w)
            hdr multiple top keep trace right vals n
          simp only [step]
          refine ⟨?_,l,r,v,w,movement,seq,fun _ => gen,eff⟩
          simp [reason,limits,OwnerFault.first,good,OwnerFault.revision,seq,gen]

end Program.OwnerFlow
