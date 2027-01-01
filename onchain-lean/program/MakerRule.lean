import MakerPublish
import Venue.Governance

/-! Independent maker-v1 publication rule. The address service checks the
supplied bump, as opposed to searching for a bump on an existing account.
Time is the signed Unix timestamp. The maker's shape is read by quote. -/
namespace Program.MakerRule
open Venue Wire CashWire CashAccounts Governance

structure Env where
  program : Key
  address : List Bytes → Option Key
  slot : UInt64
  unix : Int

structure Terms where
  epoch : Nat
  previous : Nat
  anchor : Nat

def selector : Bytes := [129,177,182,160,184,224,219,5]
def bookTag : Bytes := [121,34,121,35,91,62,85,222]
def priceTag : Bytes := [50,107,127,61,83,36,39,75]
def eventTag : Bytes := [161,182,51,133,25,192,179,140]

def bookSeeds (b : Raw) : List Bytes :=
  [[98,111,111,107],field b 10 32,field b 106 32,[byte b 9]]

def priceSeeds (b a : Raw) : List Bytes :=
  [[112,114,105,99,101],asBytes b.account.key,[byte a 9]]

def terms (ix : Bytes) : Terms := ⟨read ix 8 8,read ix 16 8,read ix 24 8⟩

def bound (e : Env) (r : Raw) (size : Nat) (tag : Bytes) (seeds : List Bytes) :=
  r.account.program == e.program && size ≤ r.data.length && r.data.take 8 == tag &&
    e.address seeds == some r.account.key && byte r 8 == 1

def authorized (e : Env) (actor b : Raw) :=
  actor.signer && (actor.account.key == key b 10 ||
    (actor.account.key == key b 142 && e.slot.toNat < read b.data 174 8))

def current (e : Env) (q : Terms) (b a : Raw) :=
  q.epoch == read b.data 182 8 && q.previous == read a.data 50 8 &&
    q.previous < 2^64-1 && 0 ≤ e.unix && e.unix < 2^63 && 1 ≤ q.anchor && q.anchor ≤ 1000000

def valid (e : Env) (ix : Bytes) (actor b a : Raw) :=
  ix.take 8 == selector && 32 ≤ ix.length &&
  bound e b 619 bookTag (bookSeeds b) && bound e a 82 priceTag (priceSeeds b a) &&
  key a 10 == b.account.key && a.account.writable && authorized e actor b && current e (terms ix) b a

def body (e : Env) (q : Terms) :=
  encode 8 q.epoch ++ encode 8 (q.previous+1) ++ encode 8 q.anchor ++
    encode 8 e.slot.toNat ++ encode 8 e.unix.toNat

def revised (e : Env) (q : Terms) (a : Raw) := {a with data := put a.data 42 (body e q)}

def event (e : Env) (q : Terms) (b : Raw) :=
  eventTag ++ [1] ++ asBytes b.account.key ++ body e q

def result (e : Env) (ix : Bytes) (actor b a : Raw) :=
  ([actor,b,revised e (terms ix) a],[event e (terms ix) b])

def publish (e : Env) (ix : Bytes) : List Raw → Option (List Raw × List Bytes)
  | [actor,b,a] => if valid e ix actor b a then some (result e ix actor b a) else none
  | _ => none

theorem exact {e : Env} {ix : Bytes} {xs : List Raw} {out : List Raw × List Bytes} :
    publish e ix xs = some out ↔ ∃ actor b a, xs = [actor,b,a] ∧ valid e ix actor b a = true ∧
      result e ix actor b a = out := by
  rcases xs with _|⟨actor,_|⟨b,_|⟨a,_|⟨z,rest⟩⟩⟩⟩ <;> simp [publish]
  exact ⟨fun h => ⟨actor,b,a,⟨rfl,rfl,rfl⟩,h⟩,by rintro ⟨_,_,_,⟨rfl,rfl,rfl⟩,h⟩;exact h⟩

theorem lengths (e : Env) (q : Terms) (b : Raw) :
    (body e q).length = 40 ∧ (event e q b).length = 81 := by
  simp [event,eventTag,asBytes,body,width]

theorem stored (e : Env) (q : Terms) (a : Raw) (size : 82 ≤ a.data.length) :
    (revised e q a).data.length = a.data.length ∧
    (revised e q a).data.take 42 = a.data.take 42 ∧
    ((revised e q a).data.drop 42).take 40 = body e q ∧
    (revised e q a).data.drop 82 = a.data.drop 82 := by
  have len := (lengths e q a).1
  have eq := overwrite a.data (body e q) 42 (by omega)
  rw [len] at eq
  exact eq

end Program.MakerRule
