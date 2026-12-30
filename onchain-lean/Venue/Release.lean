import Venue.Tick

/-! Isolated release under the unified plan. The whole-atom payment and the
exact contribution to a cohort use distinct units. -/
namespace Venue.Release
open Wire CashAccounts CashWire Governance Creation Portfolio

structure Payment where
  left : UInt64
  right : UInt64
  collection : Collection

def payment (cash destination held n : UInt64) (x : Row) : Option Payment := do
  let (available,[y]) ← plan cash.toNat held.toNat n.toNat [x] | none
  guard (0 ≤ available && available ≤ (cash.toNat : Int))
  let (l,r) ← Transfer.move Custody.limit (UInt64.ofNat available.toNat) destination n
  return ⟨l,r,y⟩

theorem releaseFunded {cash destination held n : UInt64} {x : Row} {p : Payment}
    (h : payment cash destination held n x = some p) :
    0 < n.toNat ∧ held.toNat ≤ p.left.toNat ∧ p.right.toNat = destination.toNat+n.toNat ∧
    (p.left.toNat : Int)+p.right.toNat+p.collection.atoms = (cash.toNat : Int)+destination.toNat ∧
    p.collection.atoms*unit = p.collection.pool+p.collection.dust ∧
    0 ≤ p.collection.dust ∧ p.collection.dust < unit ∧
    n.toNat ≤ capacity cash.toNat held.toNat [x] := by
  unfold payment at h
  cases hp : plan cash.toNat held.toNat n.toNat [x] with
  | none => simp [hp] at h
  | some pair =>
    obtain ⟨available,cs⟩ := pair
    have had := admission.mp hp
    have hf := funded hp
    have hr := reconciled [x]
    rw [← had.2.2.2.2.2.2.2.2] at hr
    rcases cs with _|⟨y,_|⟨_,_⟩⟩ <;> simp [hp,Option.bind_eq_some_iff,guard,Prod.exists] at h
    obtain ⟨⟨ha,hb⟩,l,r,hm,rfl⟩ := h
    have he : (UInt64.ofNat available.toNat).toNat = available.toNat := by
      rw [UInt64.toNat_ofNat', Nat.mod_eq_of_lt (by have := cash.toNat_lt; omega)]
    have ht := Transfer.move_iff.mp hm
    rw [he] at ht
    simp only [List.map_cons,List.map_nil,List.sum_cons,List.sum_nil,Int.add_zero] at hf hr
    simp only
    omega

def credit (l : Raw) (debit : Nat) : Option Raw := do
  if debit == 0 then return l
  let active := read l.data 44 8
  let settlement := read l.data 60 8
  guard (debit ≤ active && active + settlement + read l.data 52 8 ≤ 10^15)
  let seq ← Transfer.next (word l 68)
  let data := put (put l.data 44 (encode 8 (active-debit))) 60 (encode 8 (settlement+debit))
  return {l with data := write64 data 68 seq}

theorem reclassifies {l post : Raw} {n : Nat} (h : credit l n = some post)
    (size : l.data.length = 76) :
    read post.data 44 8 + n = read l.data 44 8 ∧
    read post.data 60 8 = read l.data 60 8 + n ∧
    read post.data 52 8 = read l.data 52 8 ∧
    (word post 68).toNat = (word l 68).toNat + (if n = 0 then 0 else 1) := by
  by_cases hz : n = 0
  · simp [credit,hz] at h; subst post; simp [hz]
  simp [credit,hz,guard,Option.bind_eq_some_iff] at h
  obtain ⟨hb,s,hs,rfl⟩ := h
  let k := read l.data 44 8 - n
  let b := put l.data 44 (encode 8 k)
  let x := read l.data 60 8+n
  let c := put b 60 (encode 8 x)
  have h1 : 44+(encode 8 k).length ≤ l.data.length := by rw [width]; omega
  have h2 : b.length = 76 := (overwrite _ _ _ h1).1.trans size
  have h3 : 60+(encode 8 x).length ≤ b.length := by rw [width]; omega
  have h4 : c.length = 76 := (overwrite _ _ _ h3).1.trans h2
  simp only [word]
  rw [disjoint64 c 68 s (by omega) 44 8 (by decide),
    disjointPut b _ _ 44 8 h3 (by left; decide),read_put l.data 44 8 k (by omega) (by unfold k; omega),
    disjoint64 c 68 s (by omega) 60 8 (by decide),read_put b 60 8 x (by omega) (by unfold x; omega),
    disjoint64 c 68 s (by omega) 52 8 (by decide),disjointPut b _ _ 52 8 h3 (by left; decide),
    disjointPut _ _ _ 52 8 h1 (by right; rw [width]; decide),read_write64 c 68 s (by omega),
    UInt64.ofNat_toNat]
  have := Transfer.next_iff.mp hs
  simp only [word] at this
  unfold k x
  refine ⟨by omega,rfl,rfl,?_⟩
  simp only [hz,ite_false]
  exact this

def leg (p : Raw) : Rivalt.Risk.Leg :=
  ⟨RiskWire.signed p.data 57 8,RiskWire.signed p.data 65 16,RiskWire.signed p.data 97 16,
    RiskWire.signed p.data 113 16,RiskWire.signed p.data 81 16⟩

def authorized (e : Env) (owner d m p layout rec l : Raw) : Bool :=
  let id := field p 53 4
  owner.signer && domain e d && Registry.user e m 0 && m.account.writable &&
    key m 42 == owner.account.key && key m 10 == d.account.key && byte m 79 == 0 &&
    record e p [seed "iso",asBytes m.account.key,id,field p 42 2] 157 [103,169,71,192,114,182,83,62] &&
    key p 10 == m.account.key && byte p 44 == 0 && p.account.writable &&
    Registry.layoutOK e layout && field layout 42 4 == id && key layout 10 == d.account.key &&
    record e rec [seed "exec",asBytes p.account.key] 124 [133,201,182,206,224,111,45,168] &&
    rec.account.writable && key rec 10 == p.account.key && key rec 42 == d.account.key &&
    record e l [seed "cash",field d 10 2,zeros 2] 76 [127,58,92,88,165,5,130,155] &&
    l.account.writable && key l 10 == d.account.key && read l.data 42 2 == 0

def memberLog (whereAt : Bytes) (x : Tick.Member) : Bytes :=
  if whereAt.head? == some 1 then
    whereAt ++ Cross.enc 16 x.q ++ Cross.enc 16 x.weight ++ Cross.enc 16 x.cash
  else [0]

def changeLog (d layout rec : Raw) (seq : UInt64) (old after : Tick.Member) (dest : Bytes) :=
  [34,32,7,3,69,125,186,105,7] ++ asBytes d.account.key ++ field layout 42 4 ++
    field rec 79 2 ++ field rec 10 32 ++ encode 8 seq.toNat ++
    memberLog (field rec 81 27) old ++ memberLog dest after

theorem noPageEvent (d l r : Raw) (s : UInt64) (x y : Tick.Member) (dest : Bytes)
    (off : (field r 81 27).head? ≠ some 1) (off' : dest.head? ≠ some 1) :
    changeLog d l r s x y dest =
      [34,32,7,3,69,125,186,105,7] ++ asBytes d.account.key ++ field l 42 4 ++
        field r 79 2 ++ field r 10 32 ++ encode 8 s.toNat ++ [0,0] := by
  simp [changeLog,memberLog,off,off']

def dispatch (e : Env) (ix : Bytes) (xs : List Raw) : Option (List Raw × List Bytes) := do
  guard (ix.length == 16 && ix.take 8 == [249,107,76,14,37,168,161,101])
  let owner::d::m::p::layout::rec::l::others := xs | none
  guard (authorized e owner d m p layout rec l && others.length ≤ 64)
  let id := field p 53 4
  let (market,_) ← e.derive [seed "market",id]
  let (state,_) ← e.derive [seed "mstate",id]
  let (risk,_) ← e.derive [seed "risk_snap",field d 10 2,id]
  let (settlement,_) ← e.derive [seed "settle",id,zeros 2]
  let keys : RiskWire.Keys := ⟨market,state,risk,settlement⟩
  let x ← RiskWire.load e.runtime e.clock d.account.key others keys (UInt32.ofNat (decode id)) (leg p)
  let n := UInt64.ofNat (read ix 8 8)
  let cash := word p 45
  let held := word p 137
  let fraction := read p.data 149 8
  let orders := read p.data 145 4 != 0
  guard ((held == 0 || orders) && fraction < 10^12 && cash.toNat*10^12+fraction ≤ 10^27)
  let out ← payment cash (word m 83) held n x
  let y := out.collection
  let old := Tick.contribution x.leg cash.toNat fraction
  let after := Tick.contribution y.position out.left.toNat fraction
  let change ← Tick.migrate e layout rec others old after orders
  let stage ← Cross.credit e.runtime d.account.key p.account.key ⟨m,change.pages,change.used,[]⟩ keys x y
  guard (Cross.accountSet others stage.used)
  let ledger ← credit l y.atoms.toNat
  let rseq ← Transfer.next (word rec 108)
  let seq ← Transfer.next (word m 101)
  let data := Cross.enc 16 y.position.checkpoint ++ Cross.enc 16 y.position.trading ++ Cross.enc 16 y.position.funding
  let ip := {p with data := put (write64 p.data 45 out.left) 81 data}
  let margin := {m with data := write64 (write64 m.data 83 out.right) 101 seq}
  let updated := {rec with data := write64 (put rec.data 81 change.location) 108 rseq}
  let event := movement ⟨7,d.account.key,UInt64.ofNat e.clock.slot,seq,2,owner.account.key,
    p.account.key,m.account.key,n,out.left,out.right⟩
  return (owner::d::margin::ip::layout::updated::ledger::stage.remaining,stage.logs ++ [changeLog d layout rec rseq old after change.location,event])

end Venue.Release
